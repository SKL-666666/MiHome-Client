/*
 * 米居（MiJu）摄像头 P2P 直播 — MPEG-TS 封装。
 * 参照 micam server/TsMuxer.java：只封装不解码，AVPlayer 通过 dataSrc 顺序消费。
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import { MediaPacket, CODEC_H264 } from './MissMedia';

const PACKET_SIZE = 188;
const SYNC_BYTE = 0x47;
const MAX_PAYLOAD = 184;
const PCR_FIELD_LEN = 7;

const PID_PAT = 0x0000;
const PID_PMT = 0x1000;
const PID_VIDEO = 0x0100;

const STREAM_TYPE_H264 = 0x1B;
const STREAM_TYPE_H265 = 0x24;
const STREAM_ID_VIDEO = 0xE0;

const CLOCK_HZ = 90000;
const PTS_OFFSET = 27000;
const TABLE_INTERVAL_FRAMES = 20;
const NOMINAL_FRAME_MS = 50;
const MAX_PLAUSIBLE_GAP_MS = 1000;

export class TsMuxer {
  private readonly streamType: number;
  private patCounter = 0;
  private pmtCounter = 0;
  private videoCounter = 0;
  private clockStarted = false;
  private previousTimestampMs = 0;
  private elapsedMs = 0;
  private framesSinceTables = 2147483647;
  private output: Uint8Array[] = [];

  constructor(codecId: number) {
    this.streamType = codecId === CODEC_H264 ? STREAM_TYPE_H264 : STREAM_TYPE_H265;
  }

  /** 生成一个访问单元的 TS 包序列（可能为空数组：等待关键帧时跳过）。 */
  write(packet: MediaPacket): Uint8Array[] {
    if (this.framesSinceTables >= TABLE_INTERVAL_FRAMES || MissTs.isKeyframe(packet)) {
      this.writePat();
      this.writePmt();
      this.framesSinceTables = 0;
    }
    this.framesSinceTables += 1;

    const elapsed = this.advanceClock(packet.timestampMs);
    const clock = elapsed * CLOCK_HZ / 1000;
    this.writeVideo(packet.payload, PTS_OFFSET + clock, clock, MissTs.isKeyframe(packet));
    const out = this.output;
    this.output = [];
    return out;
  }

  private advanceClock(timestampMs: number): number {
    if (!this.clockStarted) {
      this.clockStarted = true;
      this.previousTimestampMs = timestampMs;
      return this.elapsedMs;
    }
    const delta = timestampMs - this.previousTimestampMs;
    this.previousTimestampMs = timestampMs;
    this.elapsedMs += (delta > 0 && delta <= MAX_PLAUSIBLE_GAP_MS) ? delta : NOMINAL_FRAME_MS;
    return this.elapsedMs;
  }

  private emit(packet: Uint8Array): void {
    this.output.push(packet);
  }

  private writePat(): void {
    const section = new Uint8Array(12);
    section[0] = 0x00;
    section[1] = 0xB0;
    section[2] = 0x0D;
    section[3] = 0x00;
    section[4] = 0x01;
    section[5] = 0xC1;
    section[6] = 0x00;
    section[7] = 0x00;
    section[8] = 0x00;
    section[9] = 0x01;
    section[10] = 0xE0 | (PID_PMT >> 8);
    section[11] = PID_PMT & 0xFF;
    this.writeSection(PID_PAT, section, this.patCounter);
    this.patCounter = (this.patCounter + 1) & 0x0F;
  }

  private writePmt(): void {
    const section = new Uint8Array(17);
    section[0] = 0x02;
    section[1] = 0xB0;
    section[2] = 0x12;
    section[3] = 0x00;
    section[4] = 0x01;
    section[5] = 0xC1;
    section[6] = 0x00;
    section[7] = 0x00;
    section[8] = 0xE0 | (PID_VIDEO >> 8);
    section[9] = PID_VIDEO & 0xFF;
    section[10] = 0xF0;
    section[11] = 0x00;
    section[12] = this.streamType & 0xFF;
    section[13] = 0xE0 | (PID_VIDEO >> 8);
    section[14] = PID_VIDEO & 0xFF;
    section[15] = 0xF0;
    section[16] = 0x00;
    this.writeSection(PID_PMT, section, this.pmtCounter);
    this.pmtCounter = (this.pmtCounter + 1) & 0x0F;
  }

  private writeSection(pid: number, section: Uint8Array, counter: number): void {
    const packet = new Uint8Array(PACKET_SIZE);
    packet.fill(0xFF);
    packet[0] = SYNC_BYTE;
    packet[1] = 0x40 | (pid >> 8);
    packet[2] = pid & 0xFF;
    packet[3] = 0x10 | counter;
    packet[4] = 0x00;
    packet.set(section, 5);
    TsMuxer.writeBe32At(packet, 5 + section.length, TsMuxer.crc32Mpeg(section));
    this.emit(packet);
  }

  private writeVideo(accessUnit: Uint8Array, pts: number, pcr: number, keyframe: boolean): void {
    const pes = TsMuxer.buildPesHeader(pts);
    const payloadLength = pes.length + accessUnit.length;
    let written = 0;
    let first = true;

    while (written < payloadLength) {
      const packet = new Uint8Array(PACKET_SIZE);
      packet[0] = SYNC_BYTE;
      packet[1] = (first ? 0x40 : 0x00) | (PID_VIDEO >> 8);
      packet[2] = PID_VIDEO & 0xFF;

      const remaining = payloadLength - written;
      const useAdaptation = first || remaining < MAX_PAYLOAD;
      let fieldLength = first ? PCR_FIELD_LEN : 0;
      let capacity: number;
      if (useAdaptation) {
        capacity = MAX_PAYLOAD - 1 - fieldLength;
        if (remaining < capacity) {
          fieldLength += capacity - remaining;
          capacity = remaining;
        }
      } else {
        capacity = MAX_PAYLOAD;
      }

      let offset: number;
      if (useAdaptation) {
        packet[3] = 0x30 | this.videoCounter;
        offset = TsMuxer.writeAdaptationField(packet, fieldLength, first, keyframe, pcr);
      } else {
        packet[3] = 0x10 | this.videoCounter;
        offset = 4;
      }
      this.videoCounter = (this.videoCounter + 1) & 0x0F;

      const chunk = Math.min(capacity, remaining);
      TsMuxer.copyPayload(packet, offset, pes, accessUnit, written, chunk);
      written += chunk;
      first = false;
      this.emit(packet);
    }
  }

  private static copyPayload(packet: Uint8Array, offset: number, pes: Uint8Array, unit: Uint8Array,
                             from: number, length: number): void {
    let done = 0;
    while (done < length) {
      const position = from + done;
      if (position < pes.length) {
        const take = Math.min(pes.length - position, length - done);
        packet.set(pes.subarray(position, position + take), offset + done);
        done += take;
      } else {
        const take = length - done;
        packet.set(unit.subarray(position - pes.length, position - pes.length + take), offset + done);
        done += take;
      }
    }
  }

  private static writeAdaptationField(packet: Uint8Array, fieldLength: number, withPcr: boolean,
                                      keyframe: boolean, pcr: number): number {
    packet[4] = fieldLength & 0xFF;
    let index = 5;
    if (fieldLength > 0) {
      let flags = 0;
      if (keyframe) {
        flags |= 0x40;
      }
      if (withPcr) {
        flags |= 0x10;
      }
      packet[index++] = flags & 0xFF;
      if (withPcr) {
        packet[index++] = (pcr >>> 25) & 0xFF;
        packet[index++] = (pcr >>> 17) & 0xFF;
        packet[index++] = (pcr >>> 9) & 0xFF;
        packet[index++] = (pcr >>> 1) & 0xFF;
        packet[index++] = (((pcr & 1) << 7) | 0x7E) & 0xFF;
        packet[index++] = 0x00;
      }
      while (index < 5 + fieldLength) {
        packet[index++] = 0xFF;
      }
    }
    return 5 + fieldLength;
  }

  private static buildPesHeader(pts: number): Uint8Array {
    const header = new Uint8Array(14);
    header[0] = 0x00;
    header[1] = 0x00;
    header[2] = 0x01;
    header[3] = STREAM_ID_VIDEO;
    header[4] = 0x00;
    header[5] = 0x00;
    header[6] = 0x80;
    header[7] = 0x80;
    header[8] = 0x05;
    TsMuxer.writePts(header, 9, pts, 0x02);
    return header;
  }

  private static writePts(out: Uint8Array, offset: number, value: number, prefix: number): void {
    out[offset] = ((prefix << 4) | (((value >>> 30) & 0x07) << 1) | 0x01) & 0xFF;
    out[offset + 1] = ((value >>> 22) & 0xFF);
    out[offset + 2] = ((((value >>> 15) & 0x7F) << 1) | 0x01) & 0xFF;
    out[offset + 3] = ((value >>> 7) & 0xFF);
    out[offset + 4] = (((value & 0x7F) << 1) | 0x01) & 0xFF;
  }

  private static writeBe32At(out: Uint8Array, offset: number, value: number): void {
    out[offset] = (value >>> 24) & 0xFF;
    out[offset + 1] = (value >>> 16) & 0xFF;
    out[offset + 2] = (value >>> 8) & 0xFF;
    out[offset + 3] = value & 0xFF;
  }

  static crc32Mpeg(data: Uint8Array): number {
    let crc = 0xFFFFFFFF;
    for (let i = 0; i < data.length; i++) {
      crc = crc ^ ((data[i] & 0xFF) << 24);
      for (let j = 0; j < 8; j++) {
        crc = (crc & 0x80000000) !== 0 ? ((crc << 1) ^ 0x04C11DB7) | 0 : (crc << 1) | 0;
      }
    }
    return crc | 0;
  }
}

class MissTs {
  static isKeyframe(packet: MediaPacket): boolean {
    return (packet.flags & 1) !== 0;
  }
}
