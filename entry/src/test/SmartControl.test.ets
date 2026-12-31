// SPDX-License-Identifier: GPL-3.0-or-later
import { describe, expect, it } from '@ohos/hypium';
import {
  airerMotorValue,
  airerMotionKindFromLabel
} from '../main/ets/utils/AirerControl';
import {
  isSwitchCategoryDevice,
  isWirelessModeValue,
  isWirelessOnlyModeLabel,
  switchModePlans
} from '../main/ets/utils/SwitchMode';
import { CapabilityControlType, PropertyControlDescriptor } from '../main/ets/components/CapabilityRenderer';
import { parseMIoTSpecInstance } from '../main/ets/models/MIotSpecModels';

function motorControl(options: string[], values: Object[]): PropertyControlDescriptor {
  return {
    siid: 2,
    piid: 2,
    type: CapabilityControlType.SELECT,
    label: '电机控制',
    format: 'uint8',
    unit: '',
    min: 0,
    max: 5,
    step: 1,
    options: options,
    optionValues: values,
    readable: false,
    writable: true,
    isPower: false,
    isCommon: true
  };
}

const SWITCH_SPEC = JSON.parse(`{
  "type": "urn:miot-spec-v2:device:switch:0000A003:test:1",
  "description": "Switch",
  "services": [
    {
      "iid": 1,
      "type": "urn:miot-spec-v2:service:device-information:00007801:test:1",
      "description": "Device Information",
      "properties": [],
      "actions": []
    },
    {
      "iid": 2,
      "type": "urn:miot-spec-v2:service:switch:0000780C:test:1",
      "description": "Left Switch",
      "properties": [
        {
          "iid": 1,
          "type": "urn:miot-spec-v2:property:on:00000006:test:1",
          "description": "On",
          "format": "bool",
          "access": ["read", "write", "notify"],
          "value-list": [],
          "value-range": null
        },
        {
          "iid": 2,
          "type": "urn:miot-spec-v2:property:mode:00000008:test:1",
          "description": "Mode",
          "format": "uint8",
          "access": ["read", "write", "notify"],
          "value-list": [
            { "value": 0, "description": "Wired And Wireless" },
            { "value": 1, "description": "Wireless" }
          ],
          "value-range": null
        }
      ],
      "actions": [
        {
          "iid": 1,
          "type": "urn:miot-spec-v2:action:toggle:00002811:test:1",
          "description": "Toggle",
          "in": []
        }
      ]
    }
  ]
}`) as Record<string, Object>;

export default function smartControlTest() {
  describe('CategoryControls', () => {
    it('airerMotorChoosesPlainDirectionOverLimitVariant', 0, () => {
      const control = motorControl(
        ['Pause', 'Up While Set Limit', 'Up', 'Down While Set Limit', 'Down', 'Pause'],
        [0, 4, 1, 5, 2, 3]
      );
      expect(airerMotorValue(control, 'up')).assertEqual(1);
      expect(airerMotorValue(control, 'down')).assertEqual(2);
      expect(airerMotorValue(control, 'pause')).assertEqual(0);
    });
    it('airerMotorSupportsChineseAndPreference', 0, () => {
      const control = motorControl(['上升', '下降至下限', '下降', '暂停'], [1, 5, 2, 0]);
      expect(airerMotorValue(control, 'up')).assertEqual(1);
      expect(airerMotorValue(control, 'down')).assertEqual(2);
      expect(airerMotorValue(control, 'pause')).assertEqual(0);
    });
    it('airerMotorRecognizesMijiaRaiseLowerAndLimitVariants', 0, () => {
      const control = motorControl(['暂停', '升高', '降低', '暂停', '设限时上升', '设限时降低'],
        [0, 1, 2, 3, 4, 5]);
      expect(airerMotionKindFromLabel('升高')).assertEqual('up');
      expect(airerMotionKindFromLabel('降低')).assertEqual('down');
      expect(airerMotorValue(control, 'up')).assertEqual(1);
      expect(airerMotorValue(control, 'down')).assertEqual(2);
      expect(airerMotorValue(control, 'pause')).assertEqual(0);
    });
    it('airerStatusWordsAreClassified', 0, () => {
      expect(airerMotionKindFromLabel('Rising')).assertEqual('up');
      expect(airerMotionKindFromLabel('Down')).assertEqual('down');
      expect(airerMotionKindFromLabel('Stop Upper Limit')).assertEqual('pause');
      expect(airerMotionKindFromLabel('下降')).assertEqual('down');
      expect(airerMotionKindFromLabel('暂停')).assertEqual('pause');
    });
    it('wirelessModeDetectedFromSpecCategoryAndMode', 0, () => {
      expect(isWirelessOnlyModeLabel('Wireless')).assertTrue();
      expect(isWirelessOnlyModeLabel('Wired And Wireless')).assertFalse();
      expect(isWirelessOnlyModeLabel('无线开关')).assertTrue();
      expect(isWirelessOnlyModeLabel('有线和无线开关')).assertFalse();
      expect(isSwitchCategoryDevice('urn:miot-spec-v2:device:switch:0000A003:test:1', 'x', 'y')).assertTrue();
      const spec = parseMIoTSpecInstance(SWITCH_SPEC);
      const plans = switchModePlans(spec);
      expect(plans.length).assertEqual(1);
      expect(plans[0].powerSiid).assertEqual(2);
      expect(plans[0].powerPiid).assertEqual(1);
      expect(plans[0].modeSiid).assertEqual(2);
      expect(plans[0].modePiid).assertEqual(2);
      expect(plans[0].actionSiid).assertEqual(2);
      expect(plans[0].actionAiid).assertEqual(1);
      expect(isWirelessModeValue(plans[0], 1)).assertTrue();
      expect(isWirelessModeValue(plans[0], '1')).assertTrue();
      expect(isWirelessModeValue(plans[0], 0)).assertFalse();
    });
  });
}
