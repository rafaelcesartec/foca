"""O agendamento promove a versão. A execução manual só testa o acesso."""
import json
import os
import plistlib
import re
import subprocess
from datetime import datetime, timedelta, timezone
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen

REPO = "rafaelcesartec/foca"
PAGE = Path("site/public/roadmap/index.html")
WEEK = timedelta(days=7)
TAG = re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+")


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def blocked_versions():
    blocked = json.loads(Path(__file__).with_name("blocked-releases.json").read_text())
    if not isinstance(blocked, dict) or any(not TAG.fullmatch(tag) or not isinstance(reason, str) or not reason.strip()
                                            for tag, reason in blocked.items()):
        raise ValueError("Cada bloqueio precisa de uma tag vX.Y.Z e de um motivo.")
    return blocked


def candidates(now, preview):
    pages = json.loads(output("gh", "api", "--paginate", "--slurp", f"repos/{REPO}/releases?per_page=100"))
    versions = {tuple(map(int, r["tag_name"][1:].split("."))): r for page in pages for r in page
                if not r["draft"] and TAG.fullmatch(r["tag_name"])}
    production = max(v for v, r in versions.items() if r["prerelease"] is False)
    blocked = blocked_versions()
    queue = [r for v, r in sorted(versions.items())
             if v > production and r["prerelease"] is True and r["tag_name"] not in blocked]
    if preview or not queue:
        return queue, None

    def age(release):
        return now - datetime.fromisoformat(release["published_at"].replace("Z", "+00:00"))

    early = [r for r in queue if WEEK - timedelta(days=1) <= age(r) < WEEK]
    # Uma tag republicada pode ser mais nova que a próxima da fila.
    return early, queue[0] if age(queue[0]) >= WEEK else None


def sentry_clear(tag):
    info = plistlib.loads(subprocess.check_output(["git", "show", f"refs/tags/{tag}:Info.plist"]))
    build = info["CFBundleVersion"]
    if info["CFBundleShortVersionString"] != tag[1:] or not re.fullmatch("[0-9]+", build):
        raise ValueError(f"Versão inválida na tag {tag}")
    release = f"app.foca.Foca@{tag[1:]}+{build}"
    query = urlencode(dict(project="4512562275221584", statsPeriod="90d", per_page=1,
                           query=f"release:{release} status:[unresolved,resolved,ignored]"))
    url = f"https://eu.sentry.io/api/0/organizations/4512562273255424/issues/?{query}"
    token = os.environ.get("SENTRY_TOKEN")
    if not token:
        raise RuntimeError("Falta o segredo SENTRY_FOCA_READ.")
    with urlopen(Request(url, headers={"Authorization": f"Bearer {token}"}), timeout=30) as response:
        issues = json.load(response)
        if response.status != 200 or not isinstance(issues, list):
            raise RuntimeError(f"Resposta inválida do Sentry para {release}.")
    if issues:
        print(f"::error::Ocorrência no Sentry para {release}.", flush=True)
        return False
    print(f"{release} sem ocorrências no Sentry.", flush=True)
    return True


def promote(release):
    tag = release["tag_name"]
    output("git", "config", "user.name", "github-actions[bot]")
    output("git", "config", "user.email", "41898282+github-actions[bot]@users.noreply.github.com")
    output("git", "merge", "--no-edit", f"refs/tags/{tag}")
    section = f'<section class="versao" id="{tag}"'
    html = PAGE.read_text()
    if section + " hidden>" in html:
        PAGE.write_text(html.replace(section + " hidden>", section + ">"))
        output("git", "commit", "-m", f"Changelog da {tag[1:]} no ar", "--", str(PAGE))
    elif section + ">" not in html:
        raise RuntimeError(f"Falta o changelog de {tag}.")
    if not sentry_clear(tag):
        raise RuntimeError(f"Fila parada em {tag}. Investigue antes de bloquear a versão em .github/blocked-releases.json.")
    # A versão pode ter sido retirada ou substituída durante a execução.
    _, current = candidates(datetime.now(timezone.utc), False)
    if not current or any(current[k] != release[k] for k in ("tag_name", "id", "published_at")):
        raise RuntimeError("A versão candidata mudou.")
    output("git", "push", "origin", "HEAD:refs/heads/main")
    output("gh", "release", "edit", tag, "--repo", REPO, "--prerelease=false", "--latest")
    print(f"{tag} em produção.")


def main():
    # Repetir a execução do dia não pode promover a segunda versão.
    scheduled = os.getenv("GITHUB_EVENT_NAME") == "schedule" and os.getenv("GITHUB_RUN_ATTEMPT", "1") == "1"
    early, ready = candidates(datetime.now(timezone.utc), not scheduled)
    if not early and not ready:
        print("Nenhuma versão no prazo de verificação.")
    # Uma ocorrência na prévia não deve esconder as demais nem vetar uma versão anterior.
    failures = []
    for release in early:
        print(f"Verificação sem promoção de {release['tag_name']}.", flush=True)
        if not sentry_clear(release["tag_name"]):
            failures.append(release["tag_name"])
    if ready:
        promote(ready)
    if failures:
        raise RuntimeError(f"Ocorrências na prévia de {', '.join(failures)}.")


if __name__ == "__main__":
    main()
