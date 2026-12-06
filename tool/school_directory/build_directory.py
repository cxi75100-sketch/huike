"""Build a fixed MOE snapshot from official XLS files, never from school databases.

Build-only requirements: xlrd==2.0.2, pypinyin==0.55.0 (no Flutter dependency).
Usage: python tool/school_directory/build_directory.py --source-dir <download-dir>
"""
import argparse
import collections
import hashlib
import json
import re
from pathlib import Path

import xlrd
from pypinyin import Style, lazy_pinyin, load_phrases_dict

ROOT = Path(__file__).resolve().parents[2]
SOURCE_BASE = 'https://hudong.moe.gov.cn/jyb_xxgk/s5743/s5744/202606/'
FILES = [('ordinary', 'W020260618416094865984.xls', 2952),
         ('adult', 'W020260618307096079727.xls', 244)]
SOURCE_HASHES = {'ordinary': '29c40f083b639888e429cf40b68f9a75782d1ce81131c99aabca65b65b36eaea',
                 'adult': '34765edba0ceda935ca7d4455bc2eb105b94eee8d8d4d7c9150fba327cf11bbf'}
# Contextual place-name / abbreviation readings, not all heteronyms of each character.
READINGS = {'重庆': ['chong', 'qing'], '重大': ['chong', 'da'],
            '厦门': ['xia', 'men'], '厦大': ['xia', 'da'],
            '长安': ['chang', 'an'], '长大': ['chang', 'da'],
            '长沙': ['chang', 'sha'], '长春': ['chang', 'chun'],
            '六安': ['lu', 'an'], '漯河': ['luo', 'he'],
            '蚌埠': ['beng', 'bu'], '朝阳': ['chao', 'yang']}


def build(source_dir):
    load_phrases_dict({k: [[s] for s in v] for k, v in READINGS.items()})
    alias_file = ROOT / 'tool/school_directory/aliases.json'
    aliases = json.loads(alias_file.read_text(encoding='utf-8'))
    entries, sources = [], []
    for kind, filename, expected in FILES:
        path = source_dir / filename
        assert hashlib.sha256(path.read_bytes()).hexdigest() == SOURCE_HASHES[kind], filename
        workbook = xlrd.open_workbook(str(path))
        assert workbook.nsheets == 1
        sheet = workbook.sheet_by_index(0)
        assert sheet.cell_value(2, 1) == '学校名称'
        assert sheet.cell_value(2, 2) == '学校标识码'
        province, region_count, actual_region_count = '', 0, 0
        source_count = 0
        for i in range(3, sheet.nrows):
            row = sheet.row_values(i)
            if not row[1]:
                if not row[0]:
                    continue
                match = re.fullmatch(r'(.+)[（(](\d+)所[）)]', str(row[0]).strip())
                assert match, (filename, i, row)
                if province:
                    assert region_count == actual_region_count, province
                province, region_count = match[1], int(match[2])
                actual_region_count = 0
                continue
            assert province
            source_count += 1
            actual_region_count += 1
            assert int(row[0]) == source_count
            code = str(int(row[2])) if isinstance(row[2], float) else str(row[2]).strip()
            assert re.fullmatch(r'\d{10}', code), (filename, i, code)
            name = str(row[1]).strip()
            names = [name, *aliases.get(name, {}).get('aliases', [])]
            full, initials = [], []
            for key in names:
                syllables = lazy_pinyin(key, style=Style.NORMAL, errors='default')
                full.append(''.join(syllables))
                initials.append(''.join(s[0] for s in syllables if s))
            entries.append(dict(id='moe:' + code, officialCode=code,
                                name=name, province=province,
                                city=str(row[4]).strip() if kind == 'ordinary' else '',
                                kind=kind,
                                level=str(row[5]).strip() if kind == 'ordinary' else '成人',
                                authority=str(row[3]).strip(),
                                remarks=str(row[6 if kind == 'ordinary' else 4]).strip(),
                                aliases=names[1:], pinyin=list(dict.fromkeys(full)),
                                initials=list(dict.fromkeys(initials))))
        assert region_count == actual_region_count
        assert source_count == expected, (kind, source_count)
        sources.append(dict(kind=kind, url=SOURCE_BASE + filename,
                            sha256=hashlib.sha256(path.read_bytes()).hexdigest(), count=source_count))
    assert len(entries) == len({e['id'] for e in entries}) == 3196
    assert len(entries) == len({(e['name'], e['province'], e['kind']) for e in entries})
    counts = collections.Counter(e['level'] for e in entries)
    assert counts == {'本科': 1412, '专科': 1540, '成人': 244}, counts
    assert set(aliases).issubset({e['name'] for e in entries})
    payload = dict(schemaVersion=1, publishedAt='2026-06-18', asOf='2026-06-17',
                   publisher='中华人民共和国教育部',
                   scope='中国内地普通高校与成人高校，不含港澳台',
                   sourcePage=SOURCE_BASE + 't20260618_1441074.html',
                   count=len(entries), sources=sources,
                   indexGenerator=dict(pypinyin='0.55.0', xlrd='2.0.2',
                                       contextualReadings=READINGS,
                                       aliasesSha256=hashlib.sha256(alias_file.read_bytes()).hexdigest()),
                   aliasSources=aliases, entries=entries)
    target = ROOT / 'assets/school_directory/moe_2026.json'
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(dict(counts=dict(counts), bytes=target.stat().st_size,
                          assetSha256=hashlib.sha256(target.read_bytes()).hexdigest(),
                          sources=sources), ensure_ascii=False))


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--source-dir', type=Path, required=True)
    build(parser.parse_args().source_dir)
