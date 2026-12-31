# 米家设备离线兼容性测试

在项目根目录运行现有 Hypium 单测。测试直接调用应用的规格解析、控件生成、主电源和卡片读数选择逻辑，无需账号、联网或设备。

```sh
D=/Applications/DevEco-Studio.app/Contents
export DEVECO_SDK_HOME="$D/sdk" PATH="$D/tools/node/bin:$D/tools/ohpm/bin:$PATH"
"$D/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default -p buildMode=debug test &&
grep -E '^Tests run: .*Failure: 0, Error: 0, .*Ignore: 0$' entry/.test/default/intermediates/test/coverage_data/test_result.txt
```

Hvigor 在断言失败时也可能显示 BUILD SUCCESSFUL，请以最后一行测试统计为准。

## 样本和预期

`Specs.ets` 按型号保存 60 类、299 个已发布型号的公开 MIoT 规格，保留实例完整 URN，省略注释、来源和 GATT 权限。每个型号独立运行，测试名将点替换成下划线。

`Expected.ets` 记录当前应用行为，按顺序比较控件地址和类型、动作地址、主电源、温度、湿度和全部电源通道。地址为服务 ID 加属性或动作 ID，缺项记作 `-`。权限和动作入参顺序另外与原始规格核对。重点样本包括小米 W3 三路开关、cuco.plug.cp5pro 六路电源、lumi.sensor_ht.v1 温湿度计和 M100 鱼缸（水温 2.4，提醒阈值 9.4、9.5）。绿米 lumi.remote.b286opcn01 只上报按键事件。

多键开关和面板另有独立控制用例。用模拟设备逐路写入和回读，核对原设备 ID、属性地址及状态回报。隐藏第一路后再关闭第二路，检查其余通道不受影响。新增支持拆分的型号时，在 `DeviceCompatibility.test.ets` 的 `splitModels` 中按规格顺序列出可独立控制的通道。

这些预期用于发现版本间变化。实际固件、设备响应、蓝牙及云端控制仍需真机验证。

## 增补型号

1. 从 [MIoT 型号索引](https://miot-spec.org/miot-spec-v2/instances?status=all) 选取 released 条目。在本地目录中建立 `targets.json`，内容为 `{"型号":"索引中的 type 完整值"}`。
2. 将 `https://miot-spec.org/miot-spec-v2/instance?type=<URN>` 的响应保存为该目录下的 `spec/<型号>.json`。
3. 运行 `python3 entry/src/test/compat/generate.py 本地目录 > /tmp/new-specs.ets`，将新增型号对应的行合入 `Specs.ets`。只有提供全部样本时才可整份替换。
4. 对照规格检查控件、动作和读数地址，在 `Expected.ets` 中补入该型号的预期并运行单测。更新已有型号时逐项检查差异，避免把错误行为写入预期。
