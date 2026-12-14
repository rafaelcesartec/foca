import io
import json
import os
import unittest
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

import promote


class Promocao(unittest.TestCase):
    def test_prazos_e_versoes(self):
        start = datetime(2026, 12, 14, 5, 5, 2, tzinfo=timezone.utc)
        current = dict(tag_name="v0.4.12", published_at=start.isoformat(), draft=False, prerelease=True)
        versions = [current, dict(current, tag_name="v0.4.9"), dict(current, tag_name="v0.4.10", prerelease=False),
                    dict(current, tag_name="v0.4.11", published_at=(start - timedelta(hours=12)).isoformat()),
                    dict(current, tag_name="v0.4.13", draft=True)]
        with patch.object(promote, "output", return_value=json.dumps([versions])):
            self.assertEqual(promote.candidates(start + timedelta(hours=143), False), ([], None))
            self.assertEqual(promote.candidates(start + timedelta(hours=144), False), ([current], None))
            self.assertEqual(promote.candidates(start + timedelta(hours=156), False), ([current], None))
            self.assertEqual(promote.candidates(start + timedelta(hours=168), False), ([], current))
            self.assertEqual(promote.candidates(start + timedelta(hours=169), True), ([current], None))

    def test_so_resposta_vazia_libera(self):
        plist = promote.plistlib.dumps(dict(CFBundleVersion="515", CFBundleShortVersionString="0.4.11"))
        with (patch.dict(os.environ, SENTRY_TOKEN="teste"),
              patch("subprocess.check_output", return_value=plist),
              patch.object(promote, "urlopen") as fetch):
            for data in [b'[{"status":"resolved"}]', b'[{"status":"unresolved"}]', b'{}', b'[]']:
                response = io.BytesIO(data)
                response.status = 200
                fetch.return_value = response
                if data == b'[]':
                    promote.check_sentry("v0.4.11")
                else:
                    with self.assertRaises(RuntimeError):
                        promote.check_sentry("v0.4.11")
            self.assertIn("app.foca.Foca%400.4.11%2B515", fetch.call_args.args[0].full_url)


if __name__ == "__main__":
    unittest.main()
