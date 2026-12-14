"""Check name lookup provenance and the shipped zhCN gap table, offline."""
import re
import struct
import unittest

from build_scenario_names import CN, DEST, HEADER, ITEM_SPARSE, PUBLISHED, cache_names


def entry(item, name, *, table=ITEM_SPARSE, state=1):
    data = ("这条描述不应被读成物品名\0\0\0\0" + name + "\0").encode("utf-8")
    return HEADER.pack(b"XFTH", 95, 1, 1, table, item, len(data), state) + data


class Names(unittest.TestCase):
    def test_records_must_match_id_table_and_status(self):
        data = bytearray(b"XFTH\x09\0\0\0" + bytes(36))
        data.extend(entry(278203, "法术名", table=123))
        data.extend(entry(278203, "不可用", state=3))
        data.extend(entry(278217, "维拉恩多，腐烂切割者"))
        data.extend(entry(278203, "Moonwoven Leggings"))
        data.extend(entry(278203, "月织护腿"))
        data.extend(entry(278203, "未写完")[:-2])
        self.assertEqual(list(cache_names(data, {278203})), [(278203, "月织护腿")])

    def test_shipped_names(self):
        text = DEST.read_text("utf-8")
        rows = re.findall(r'^\s*\[(\d+)\] = "([^"]+)",', text, re.M)
        names = {int(i): name for i, name in rows}
        self.assertEqual(len(names), len(rows))
        self.assertTrue(all(CN.search(n) and "#" not in n for n in names.values()))
        self.assertEqual(names[278203], "月织护腿")
        self.assertEqual(names[278217], "维拉恩多，腐烂切割者")
        self.assertEqual(names[278433], "余音回环")
        self.assertEqual(names[280450], "法力闪焰长袍")
        self.assertEqual(names[289302], "奎尔塞拉")
        self.assertTrue(PUBLISHED.keys() <= names.keys())

    def test_catalog_has_no_unresolved_english_labels(self):
        catalog = (DEST.parent / "Catalog.lua").read_text("utf-8")
        names = DEST.read_text("utf-8")
        for item, label in re.findall(r'\[(\d+)\] = \{name="([^"]*)", slot=', catalog):
            if not CN.search(label):
                self.assertIn(f"[{item}] =", names, f"Unresolved item {item}: {label}")


if __name__ == "__main__":
    unittest.main()
