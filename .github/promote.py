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


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def candidates(now, preview):
    pages = json.loads(output("gh", "api", "--paginate", "--slurp", f"repos/{REPO}/releases?per_page=100"))
    versions = {tuple(map(int, r["tag_name"][1:].split("."))): r for page in pages for r in page
                if not r["draft"] and re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", r["tag_name"])}
    production = max(v for v, r in versions.items() if r["prerelease"] is False)
    early, ready = [], []
    for v, r in sorted(versions.items()):
        # A 0.4.11 foi publicada sem o ícone do app e fica só no canal de teste.
        if v <= production or r["prerelease"] is not True or v == (0, 4, 11):
            continue
        age = now - datetime.fromisoformat(r["published_at"].replace("Z", "+00:00"))
        if age >= WEEK and not preview:
            ready.append(r)
        elif preview or age >= WEEK - timedelta(days=1):
            early.append(r)
    return early, ready[-1] if ready else None


def check_sentry(tag):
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
        if response.status != 200 or json.load(response) != []:
            raise RuntimeError(f"Ocorrência no Sentry ou resposta inválida para {release}.")
    print(f"{release} sem ocorrências no Sentry.", flush=True)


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
    check_sentry(tag)
    # A versão pode ter sido retirada ou substituída durante a execução.
    _, current = candidates(datetime.now(timezone.utc), False)
    if not current or any(current[k] != release[k] for k in ("tag_name", "id", "published_at")):
        raise RuntimeError("A versão candidata mudou.")
    output("git", "push", "origin", "HEAD:refs/heads/main")
    output("gh", "release", "edit", tag, "--repo", REPO, "--prerelease=false", "--latest")
    print(f"{tag} em produção.")


def main():
    early, ready = candidates(datetime.now(timezone.utc), os.getenv("GITHUB_EVENT_NAME") != "schedule")
    if not early and not ready:
        print("Nenhuma versão no prazo de verificação.")
    if ready:
        promote(ready)
    for release in early:
        print(f"Verificação sem promoção de {release['tag_name']}.", flush=True)
        check_sentry(release["tag_name"])


if __name__ == "__main__":
    main()
