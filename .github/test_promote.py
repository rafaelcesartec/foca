import io
import json
import os
import unittest
from datetime import datetime, timedelta, timezone
from unittest.mock import call, patch

import promote


class Promocao(unittest.TestCase):
    @patch.object(promote, "blocked_versions", lambda: {"v0.4.11": "Sem ícone"})
    def test_duas_versoes_no_mesmo_dia_saem_em_ordem(self):
        def release(version, time):
            return dict(tag_name=f"v0.4.{version}", published_at=f"2026-12-14T{time}Z",
                        draft=False, prerelease=version > 10)

        first, second = release(12, "17:00:03"), release(13, "17:10:00")
        pages = [[second, first], [release(11, "05:05:02"), release(10, "00:15:01")]]

        def run(day, preview=False):
            with patch.object(promote, "output", return_value=json.dumps(pages)):
                return promote.candidates(datetime(2026, 12, day, 5, 17, tzinfo=timezone.utc), preview)

        self.assertEqual(run(21), ([first, second], None))
        self.assertEqual(run(22, True), ([first, second], None))
        self.assertEqual(run(22), ([], first))
        with patch.object(promote, "blocked_versions", return_value={"v0.4.11": "Ícone", "v0.4.12": "Falha"}):
            self.assertEqual(run(22), ([], second))
        first["prerelease"] = False
        self.assertEqual(run(23), ([], second))
        second["prerelease"] = False
        self.assertEqual(run(24), ([], None))

    @patch.object(promote, "blocked_versions", lambda: {"v0.4.11": "Sem ícone"})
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

    def test_bloqueios_invalidos_param_a_fila(self):
        for data in ['[]', '{"0.4.12":"Falha"}', '{"v0.4.12":" "}']:
            with patch.object(promote.Path, "read_text", return_value=data), self.assertRaises(ValueError):
                promote.blocked_versions()

    def test_reexecucao_so_verifica_e_uma_ocorrencia_nao_esconde_a_seguinte(self):
        queue = [dict(tag_name="v0.4.12"), dict(tag_name="v0.4.13")]
        with (patch.dict(os.environ, GITHUB_EVENT_NAME="schedule", GITHUB_RUN_ATTEMPT="2"),
              patch.object(promote, "candidates", return_value=(queue, None)) as candidates,
              patch.object(promote, "sentry_clear", side_effect=[False, True]) as check,
              self.assertRaisesRegex(RuntimeError, "v0.4.12")):
            promote.main()
        self.assertTrue(candidates.call_args.args[1])
        self.assertEqual(check.call_args_list, [call("v0.4.12"), call("v0.4.13")])

    def test_ocorrencia_na_primeira_impede_publicacao(self):
        with (patch.object(promote, "output") as output,
              patch.object(promote, "PAGE") as page,
              patch.object(promote, "sentry_clear", return_value=False)):
            page.read_text.return_value = '<section class="versao" id="v0.4.12" hidden>'
            with self.assertRaisesRegex(RuntimeError, "Fila parada"):
                promote.promote(dict(tag_name="v0.4.12"))
            self.assertFalse(any(c.args[:2] in [("git", "push"), ("gh", "release")] for c in output.call_args_list))

    def test_falha_de_consulta_interrompe_a_execucao(self):
        queue = ([dict(tag_name="v0.4.13")], dict(tag_name="v0.4.12"))
        with (patch.object(promote, "candidates", return_value=queue),
              patch.object(promote, "sentry_clear", side_effect=TimeoutError),
              patch.object(promote, "promote") as publish, self.assertRaises(TimeoutError)):
            promote.main()
        publish.assert_not_called()

    def test_so_resposta_vazia_libera(self):
        plist = promote.plistlib.dumps(dict(CFBundleVersion="515", CFBundleShortVersionString="0.4.11"))
        with (patch.dict(os.environ, SENTRY_TOKEN="teste"),
              patch("subprocess.check_output", return_value=plist),
              patch.object(promote, "urlopen") as fetch):
            for data in [b'[{"status":"resolved"}]', b'[{"status":"unresolved"}]', b'[{"status":"ignored"}]', b'{}', b'[]']:
                response = io.BytesIO(data)
                response.status = 200
                fetch.return_value = response
                if data == b'{}':
                    with self.assertRaises(RuntimeError):
                        promote.sentry_clear("v0.4.11")
                else:
                    self.assertIs(promote.sentry_clear("v0.4.11"), data == b'[]')
            self.assertIn("app.foca.Foca%400.4.11%2B515", fetch.call_args.args[0].full_url)


if __name__ == "__main__":
    unittest.main()
