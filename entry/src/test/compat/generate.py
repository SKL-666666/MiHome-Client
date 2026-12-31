"""将本地 MIoT 规格转换成 Hypium 可直接导入的测试数据。"""
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])
targets = json.loads((root / 'targets.json').read_text(encoding='utf-8'))
fields = set("""
type description services iid properties events actions proprietary need_filter needFilter
format access unit value-list value-range precision expr value name arguments in out
""".split())


def compact(obj):
    return {key: value for key, value in obj if key in fields}


lines = ['// 由 generate.py 生成，仅用于离线单测。', 'export const specs: Record<string, string> = {']
for model, urn in sorted(targets.items()):
    source = (root / 'spec' / (model + '.json')).read_text(encoding='utf-8')
    spec = json.loads(source, object_pairs_hook=compact)
    if spec['type'] != urn and not spec['type'].startswith(urn + ':'):
        raise ValueError(f'{model} 规格与索引不一致')
    data = json.dumps(spec, ensure_ascii=False, separators=(',', ':'))
    lines.append(f'  {json.dumps(model)}: {json.dumps(data, ensure_ascii=False)},')
lines.append('}')
print("\n".join(lines))
