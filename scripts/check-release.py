"""本地发布前检查，不提交、不上传。"""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import zipfile

os.chdir(Path(__file__).resolve().parents[1])
studio = Path(os.environ.get('DEVECO_HOME', '/Applications/DevEco-Studio.app/Contents'))
os.environ.setdefault('DEVECO_SDK_HOME', str(studio / 'sdk'))
os.environ['PATH'] = f"{studio}/tools/node/bin:{studio}/tools/ohpm/bin:{os.environ['PATH']}"
hvigor = [studio / 'tools/hvigor/bin/hvigorw', '--mode', 'module', '-p', 'module=entry@default',
          '-p', 'product=default', '-p']
subprocess.run(['git', 'diff', '--check', 'HEAD'], check=True)
if subprocess.check_output(['git', 'diff', '--cached', '--name-only', '--', 'build-profile.json5']):
    raise SystemExit('根目录签名配置已暂存，请检查。')

report = Path('entry/.test/default/intermediates/test/coverage_data/test_result.txt')
report.unlink(missing_ok=True)
subprocess.run(hvigor + ['buildMode=debug', 'test'], check=True)
summary = report.read_text().strip().splitlines()[-1]
if not re.fullmatch(r'Tests run: ([1-9]\d*), Failure: 0, Error: 0, Pass: \1, Ignore: 0', summary):
    raise SystemExit(summary)
print(summary, flush=True)

subprocess.run(hvigor + ['buildMode=release', 'assembleHap'], check=True)
hap = Path('entry/build/default/outputs/default/entry-default-unsigned.hap')
expected = json.loads(Path('AppScope/app.json5').read_text())['app']
with zipfile.ZipFile(hap) as package:
    app = json.loads(package.read('module.json'))['app']
    if package.testzip() or app.get('debug') is not False or any(
        app[key] != expected[key] for key in ['bundleName', 'versionCode', 'versionName']
    ):
        raise SystemExit('安装包损坏、调试标记或应用版本异常')
    if any(name.endswith(('.p12', '.cer', '.p7b', '.pem', 'Specs.ets')) for name in package.namelist()):
        raise SystemExit('安装包包含签名材料或测试样本')
print(hap, hashlib.sha256(hap.read_bytes()).hexdigest())
