# Dois apps no mesmo Mac: o Foca Dev (make app, make run), o build de desenvolvimento, e o Foca que todo mundo instala
# (make release). O Foca Dev tem outra identidade (app.foca.Foca.dev), outro nome e outra pasta de gravações (Filmes/Foca Dev):
# preferências, permissões e gravações não se misturam com o Foca instalado. O release fica numa pasta .noindex, que o
# Spotlight ignora.
APP = $(if $(RELEASE),build/release.noindex/Foca.app,build/FocaDev.app)
ID = app.foca.Foca$(if $(RELEASE),,.dev)
ICON = $(if $(RELEASE),Foca.icon,build/icon/Foca.icon)
# Usa o certificado "Apple Development" do chaveiro, se existir. Sem ele a assinatura é ad-hoc
# e o macOS pede a permissão de gravação de tela de novo a cada build.
SIGN ?= $(or $(shell security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development[^"]*\)".*/\1/p' | head -1),-)
# Ad-hoc, o macOS identifica o app pelo hash do binário e esquece as permissões a cada build.
# shortcut: fixar só o bundle ID vale para qualquer binário com esse ID; com certificado não é usado.
ADHOC_REQ = $(if $(filter -,$(SIGN)),-r='designated => identifier "$(ID)"')
# O número do build só cresce: o Sentry separa as versões por ele. O histórico recomeçou do zero ao abrir o código
# (02/12/2026), no build 346, e os commits novos contam a partir daí.
BUILD = $(shell echo $$(( $$(git rev-list --count HEAD) + 346 )))

.PHONY: app icon banner run clean cli strings release promote

# UNIVERSAL=1 compila para Apple Silicon e Intel (o `make release` usa); no dia a dia, só a arquitetura deste Mac, mais rápido.
ARCHS = $(if $(UNIVERSAL),--arch arm64 --arch x86_64)
BIN = $(if $(UNIVERSAL),.build/out/Products/Release/Foca,.build/release/Foca)

app:
	swift build -c release $(ARCHS)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	# Apaga antes de copiar: o Foca aberto segue com o arquivo dele, e copiar por cima o derrubaria.
	rm -f $(APP)/Contents/MacOS/Foca
	cp $(BIN) $(APP)/Contents/MacOS/Foca
	# Os símbolos do build distribuído ficam ao lado do app: o Sentry precisa deles para mostrar função e linha nos relatórios.
	$(if $(RELEASE),ditto $(BIN).dSYM $(dir $(APP))Foca.dSYM)
	cp Info.plist $(APP)/Contents/Info.plist
	# Na tela o build local se chama "Foca Dev": no menu pelo CFBundleName; no Dock e no Finder pelo InfoPlist.strings de cada
	# idioma (escrito mais abaixo), que o macOS só aceita com LSHasLocalizedDisplayName e o CFBundleDisplayName igual ao nome
	# do arquivo. FocaUpdates diz que o app se atualiza (UpdateChannel); o build local não tem a chave e nunca se atualiza.
	$(if $(RELEASE),/usr/libexec/PlistBuddy -c 'Add :FocaUpdates string stable' $(APP)/Contents/Info.plist,/usr/libexec/PlistBuddy \
		-c 'Set :CFBundleIdentifier $(ID)' -c 'Set :CFBundleName "Foca Dev"' -c 'Add :FocaLibraryName string "Foca Dev"' \
		-c 'Add :CFBundleDisplayName string "$(basename $(notdir $(APP)))"' -c 'Add :LSHasLocalizedDisplayName bool true' \
		$(APP)/Contents/Info.plist)
	# O guia do comando foca vai junto: o chat do editor passa ele para o agente.
	cp docs/comando-foca.md docs/licencas-jxl.txt $(APP)/Contents/Resources/
	cp design/agentes/clawd.svg design/agentes/codex.svg $(APP)/Contents/Resources/
	# Os textos traduzidos viram os .lproj do app. O português é a chave: o pt-BR.lproj vazio faz o Mac em português
	# ficar com ela; sem a pasta, o Bundle cai no inglês (CFBundleDevelopmentRegion).
	xcrun xcstringstool compile Localizable.xcstrings -o $(APP)/Contents/Resources
	mkdir -p $(APP)/Contents/Resources/pt-BR.lproj
	touch $(APP)/Contents/Resources/pt-BR.lproj/Localizable.strings
	$(if $(RELEASE),,for l in $(APP)/Contents/Resources/*.lproj; do \
		printf '"CFBundleDisplayName" = "Foca Dev";\n"CFBundleName" = "Foca Dev";\n' > $$l/InfoPlist.strings; done)
ifndef RELEASE
	# O carimbo cobre os dois temas só na cópia local, sem tocar no catálogo de produção.
	mkdir -p $(ICON)/Assets
	cp Foca.icon/Assets/*.png design/carimbo-dev.png $(ICON)/Assets/
	jq --argjson stamp '{"name":"DEV","image-name":"carimbo-dev.png","glass":false}' \
		'.groups |= [{layers: [$$stamp], shadow: {kind: "none", opacity: 0.5}, specular: false, translucency: {enabled: false, value: 0.5}}] + .' \
		Foca.icon/icon.json > $(ICON)/icon.json
endif
	# Com caminhos relativos, o actool pode gravar em outra cópia do projeto e retornar sucesso.
	rm -f $(APP)/Contents/Resources/Assets.car $(APP)/Contents/Resources/Foca.icns
	xcrun actool "$(CURDIR)/$(ICON)" \
		--compile "$(CURDIR)/$(APP)/Contents/Resources" --app-icon Foca --platform macosx \
		--minimum-deployment-target 15.0 --output-partial-info-plist "$(CURDIR)/build/icon.plist" --output-format human-readable-text
	@test -s $(APP)/Contents/Resources/Assets.car && test -s $(APP)/Contents/Resources/Foca.icns \
		|| { echo "O ícone do Foca ficou incompleto em $(APP)."; exit 1; }
	# Só no build local (fora do RELEASE), deixa o leaks e o Instruments lerem o Foca aberto (memória, quem segura o quê).
	# Com Developer ID, o runtime protegido que a notarização exige; nele, câmera e microfone só funcionam pelo Foca.entitlements.
	codesign --force --sign "$(SIGN)" $(ADHOC_REQ) $(if $(RELEASE),,--entitlements Debug.entitlements) \
		$(if $(RELEASE),$(if $(filter-out -,$(SIGN)),--options runtime --timestamp --entitlements Foca.entitlements)) $(APP)
	# O Dock e o Finder guardam o ícone pela data da pasta do app: sem isto, um ícone novo só aparece depois de reiniciar o Mac.
	touch $(APP)

# Atualiza o Localizable.xcstrings com os textos da interface que o compilador achou. Chave que sumiu fica `stale`.
# Build path próprio: o -emit-localized-strings só roda numa compilação limpa, e assim não suja o .build.
STRINGS_DIR = build/strings
strings:
	rm -rf $(STRINGS_DIR); mkdir -p $(STRINGS_DIR)/data
	swift build --build-path $(STRINGS_DIR)/build -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc $(CURDIR)/$(STRINGS_DIR)/data
	# Só os textos do Foca: o -emit-localized-strings vale também para os pacotes (PostHog), que não entram no catálogo.
	xcrun xcstringstool sync Localizable.xcstrings --stringsdata $$(for f in Sources/Foca/*/*.swift; do \
		d=$(STRINGS_DIR)/data/$$(basename $$f .swift).stringsdata; [ -f $$d ] && echo $$d; done)

# As camadas são versionadas. Só a regeneração usa o Chrome, que preserva o desfoque das nuvens e das sombras.
icon:
	mkdir -p build/icon Foca.icon/Assets
	cp design/foca.svg build/icon/foca-escura.svg
	cp design/fundo-dia.svg design/fundo-noite.svg design/carimbo-dev.svg build/icon/
	sed -e 's/#F6F8FC/#33446B/' -e 's/#C3CEDF/#141D33/' -e 's/#9DADC6/#3B4C73/' \
		-e 's/#14161C/#E6EEFF/' -e 's/opacity="0.39"/opacity="0.2"/' -e 's/opacity="0.54"/opacity="0.34"/' \
		design/foca.svg > build/icon/foca-clara.svg
	@set -e; for layer in foca-clara foca-escura fundo-dia fundo-noite carimbo-dev; do \
		"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars \
			--user-data-dir="$(CURDIR)/build/icon/chrome" --disable-background-networking --no-first-run \
			--default-background-color=00000000 --force-device-scale-factor=1 --window-size=1024,1024 \
			--screenshot="$(CURDIR)/build/icon/$$layer.png" "file://$(CURDIR)/build/icon/$$layer.svg" \
			2>build/icon/chrome.log || { cat build/icon/chrome.log >&2; exit 1; }; \
	done
	mv build/icon/foca-clara.png build/icon/foca-escura.png build/icon/fundo-dia.png build/icon/fundo-noite.png Foca.icon/Assets/
	mv build/icon/carimbo-dev.png design/

# A capa larga (design/banner.svg) em build/banner.png. Pelo Chrome porque o sips não carrega a fonte nem o ícone.
banner:
	mkdir -p build
	"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars --allow-file-access-from-files \
		--force-device-scale-factor=1 --window-size=3000,1000 --screenshot="$(CURDIR)/build/banner.png" "file://$(CURDIR)/design/banner.svg" 2>/dev/null

# Fecha o Foca Dev aberto antes de abrir: o `open` num app já aberto só traz a janela do build antigo para a frente.
# Pelo caminho do binário, para fechar só o Dev e nunca o Foca instalado, que pode estar gravando.
# De qualquer cópia de trabalho: com um Foca Dev já aberto, o novo só o traria para a frente.
RUNNING = pgrep -f "/$(APP)/Contents/MacOS/Foca" >/dev/null
run: app
	@if $(RUNNING); then pkill -f "/$(APP)/Contents/MacOS/Foca"; while $(RUNNING); do sleep 0.1; done; fi
	open $(APP)

# Instala o comando `foca-dev` no terminal: um link para o binário do Foca Dev. O `foca` é o do Foca instalado.
cli: app
	mkdir -p $(HOME)/.local/bin
	ln -sf "$(CURDIR)/$(APP)/Contents/MacOS/Foca" $(HOME)/.local/bin/foca-dev
	@# A skill foca é do Foca instalado. A foca-dev aponta para o guia da branch, então nunca fica velha.
	@# O Codex, o Antigravity e o Grok Build leem a .agents; a cópia antiga na .codex sai para o Codex não ver duas.
	@rm -rf $(HOME)/.codex/skills/foca-dev
	@for d in $(HOME)/.claude/skills $(HOME)/.agents/skills; do \
	  if [ "$$(readlink "$$d/foca/SKILL.md")" = "$(CURDIR)/docs/comando-foca.md" ]; then rm "$$d/foca/SKILL.md"; rmdir "$$d/foca"; fi; \
	  mkdir -p "$$d/foca-dev"; \
	  printf '%s\n' '---' 'name: foca-dev' \
	    'description: Usar o Foca Dev, a versão de desenvolvimento do Foca, pelo comando foca-dev. Use só quando pedirem foca-dev ou Foca Dev, ou para testar uma funcionalidade do Foca que ainda não saiu. Para o Foca instalado, use a skill foca.' \
	    '---' '' '# Foca Dev' '' \
	    'Leia o guia completo em `$(CURDIR)/docs/comando-foca.md` e siga-o, com estas trocas:' '' \
	    '- O comando é `foca-dev` (`~/.local/bin/foca-dev`). Onde o guia diz `foca`, use `foca-dev`.' \
	    '- As gravações ficam em Filmes/Foca Dev. Nunca use o `foca` nem mexa no Foca instalado e nas gravações dele.' \
	    > "$$d/foca-dev/SKILL.md"; \
	done
	@echo "foca-dev instalado em ~/.local/bin/foca-dev (ponha ~/.local/bin no PATH se ainda não estiver) e skill foca-dev no Claude Code e na .agents (Codex, Antigravity, Grok Build)"

# A versão do Info.plist; `make release VERSION=x.y.z` a troca.
VERSION = $(shell /usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)

# Versão para baixar, em build/release.noindex: o Foca.dmg (o que a pessoa baixa no site) e o Foca.zip + SHA-256 (o que o
# Foca instalado baixa para se atualizar), e já sobe como pré-lançamento. Uso: make release VERSION=0.2.0
# São dois passos: release monta e sobe como pré-lançamento (só quem liga "Receber as novidades antes" nos Ajustes vê: `SettingsKey.testChannel`), e
# promote libera o mesmo arquivo para todo mundo. O que foi testado é o que sai, sem compilar de novo.
# Exige o certificado "Developer ID Application" no chaveiro: assina com ele e notariza o dmg (a Apple confere e devolve o
# ticket, grampeado no dmg e no app), e o Foca abre de primeira no Mac dos outros. Uma vez, antes: guardar a senha de app
# (account.apple.com › Senhas de app) no chaveiro com
#   xcrun notarytool store-credentials foca --apple-id <e-mail da conta> --team-id <Team ID>
# O Updater só aceita como atualização o app assinado por esse time.
# Pelo SHA-1 e não pelo nome: o "é" do nome volta do chaveiro com outra codificação e o codesign não acha o certificado.
DEVID := $(shell security find-identity -v -p codesigning | awk '/"Developer ID Application/ { print $$2; exit }')
NOTARY = foca
# $(call notarize,app,dmg): assina o dmg e o notariza (uma notarização só vale também para o app de dentro), e grampeia o
# ticket nos dois; o stapler falha se a Apple recusou.
notarize = $(if $(DEVID),codesign --sign "$(DEVID)" --timestamp "$(2)" \
	&& xcrun notarytool submit "$(2)" --keychain-profile $(NOTARY) --wait \
	&& xcrun stapler staple "$(2)" && xcrun stapler staple "$(1)" && spctl --assess --type execute "$(1)", \
	@echo "Sem Developer ID no chaveiro: ad-hoc, sem notarização.")
# $(call dmg,pasta,volume,nome,saída): o dmg que abre com o app e o atalho de Aplicativos lado a lado sobre a arte
# design/<nome>.svg, numa janela de 660×440 pt. A arte vai em 1x e 2x num TIFF só, nítida na Retina. O fundo, o tamanho da
# janela e as posições dos ícones moram no design/<nome>.dsstore, copiado como .DS_Store: o Finder o gravou uma vez, num dmg
# com o mesmo nome de volume e a arte em .background/fundo.tiff, e a barra de abas e a altura foram trocadas à mão no arquivo.
# Não pelo Finder a cada build: por script ele grava as opções padrão no lugar das nossas, uma vez sim e outra não. Mudar a
# janela, as posições ou o nome do volume é gravar o .dsstore de novo (dmg gravável, arrumar a janela no Finder, copiar).
define dmg
mkdir -p "$(1)/.background"
sips -s format png design/$(3).svg --out "$(1)/.background/1x.png" >/dev/null
sed 's/width="1200" height="800"/width="2400" height="1600"/' design/$(3).svg > "$(1).svg"
sips -s format png "$(1).svg" --out "$(1)/.background/2x.png" >/dev/null
tiffutil -cathidpicheck "$(1)/.background/1x.png" "$(1)/.background/2x.png" -out "$(1)/.background/fundo.tiff" 2>/dev/null
rm -f "$(1).svg" "$(1)/.background/1x.png" "$(1)/.background/2x.png"
cp design/$(3).dsstore "$(1)/.DS_Store"
hdiutil create -volname "$(2)" -srcfolder "$(1)" -ov -format UDZO "$(4)" >/dev/null
endef
# As versões ficam nas Releases do próprio repositório do código.
REPO = rafaelcesartec/foca
REL = build/release.noindex
# Envia ao Sentry os símbolos da versão montada: sem eles os relatórios de falha chegam só com endereços. Usa o login da CLI
# `sentry` deste Mac; se falhar só avisa, porque a publicação não depende disto e o dSYM fica na pasta para enviar depois.
# A organização vai pelo número, e não pelo nome: o nome (`foca-aurora`) pode ser trocado no painel, e o envio quebraria.
SENTRY = SENTRY_ORG=4512562273255424 SENTRY_PROJECT=foca sentry debug-files upload --type dsym
symbols = $(SENTRY) $(1)/Foca.dSYM || echo "Símbolos NÃO enviados ao Sentry. Rode: sentry auth login && $(SENTRY) $(1)/Foca.dSYM"
# As versões ficam na aba Lançados do roadmap.
CHANGELOG = site/public/roadmap/index.html
# Horas mínimas no canal de teste antes do `make promote` liberar a versão para todo mundo: uma semana, o padrão do mercado
# (o lançamento em fases da App Store leva 7 dias; o 1Password lança como estável a beta da semana anterior).
SOAK = 168
release:
	@test "$(origin VERSION)" = "command line" || { echo "uso: make release VERSION=x.y.z"; exit 1; }
	@test -n "$(DEVID)" || { echo "Sem o certificado Developer ID no chaveiro: o atualizador recusa app sem ele, então nada sai ad-hoc."; exit 1; }
	@# A versão sai do commit: a tag tem de ser exatamente o app montado.
	@# shortcut: o Info.plist fica de fora porque um release que falhou já trocou a versão nele; muda pouco e à mão.
	@test -z "$$(git status --porcelain -- $(APP_FILES) ':!Info.plist')" \
		|| { echo "A versão sai do commit: faça commit ou descarte as mudanças antes de lançar:"; git status --short -- $(APP_FILES) ':!Info.plist'; exit 1; }
	@grep -q '<section class="versao" id="v$(VERSION)"' $(CHANGELOG) \
		|| { echo "Falta a v$(VERSION) no topo de Lançados em $(CHANGELOG) (e as chaves changelog.v... nos 5 site/i18n)."; exit 1; }
	swift test
	@# sed e não PlistBuddy/plutil: eles reordenam as chaves do Info.plist e sujam o diff.
	sed -i '' -e '/CFBundleShortVersionString/{n;s|<string>.*</string>|<string>$(VERSION)</string>|;}' \
		-e '/<key>CFBundleVersion/{n;s|<string>.*</string>|<string>$(BUILD)</string>|;}' Info.plist
	rm -rf $(REL); mkdir -p $(REL)
	$(MAKE) app UNIVERSAL=1 RELEASE=1 SIGN="$(or $(DEVID),-)"
	@# O dmg abre com o Foca e o atalho para Aplicativos lado a lado: é só arrastar um para o outro.
	mkdir -p $(REL)/dmg
	ditto $(REL)/Foca.app $(REL)/dmg/Foca.app
	ln -s /Applications $(REL)/dmg/Applications
	$(call dmg,$(REL)/dmg,Foca,dmg,$(REL)/Foca.dmg)
	$(call notarize,$(REL)/Foca.app,$(REL)/Foca.dmg)
	@# O mesmo dmg com a versão no nome: é o que o botão do site baixa. O Foca.dmg fica para os endereços fixos (Homebrew, README).
	cp $(REL)/Foca.dmg $(REL)/foca-$(VERSION).dmg
	@# O zip depois do stapler: a atualização leva o app com o ticket.
	ditto -c -k --sequesterRsrc --keepParent $(REL)/Foca.app $(REL)/Foca.zip
	shasum -a 256 $(REL)/Foca.zip | cut -d' ' -f1 > $(REL)/Foca.zip.sha256
	printf 'Foca %s\n\nDownload foca-$(VERSION).dmg, open it and drag Foca to Applications. See https://foca.rafaelcesar.com\n\nSHA-256 of Foca.zip: %s\n' \
		"$(VERSION)" "$$(cat $(REL)/Foca.zip.sha256)" > $(REL)/notes.md
	@# Sobe como pré-lançamento: a tag vai sozinha (a Release precisa dela no GitHub). O changelog da versão fica escondido
	@# no site até o `make promote`, então o git push da main pode sair a qualquer hora.
	sed -i '' 's|<section class="versao" id="v$(VERSION)">|<section class="versao" id="v$(VERSION)" hidden>|' $(CHANGELOG)
	git add Info.plist $(CHANGELOG)
	git commit -m "Foca $(VERSION)"
	git tag v$(VERSION)
	git push origin v$(VERSION)
	gh release create v$(VERSION) $(REL)/foca-$(VERSION).dmg $(REL)/Foca.dmg $(REL)/Foca.zip $(REL)/Foca.zip.sha256 --repo $(REPO) --verify-tag --prerelease --title "Foca $(VERSION)" --notes-file $(REL)/notes.md
	@$(call symbols,$(REL))
	@echo "\nFoca $(VERSION) no ar só para o canal de teste (Ajustes › Receber as novidades antes)."
	@echo "Deu certo: make promote VERSION=$(VERSION)"
	@echo "Deu errado: adicione v$(VERSION) e o motivo em .github/blocked-releases.json, envie à main e lance a correção na versão seguinte."

# Libera para todo mundo a versão que o `make release` subiu: envia o código e a tag (o site publica o changelog) e tira a
# marca de pré-lançamento. O envio vem antes: se ele falha, nada foi liberado.
promote:
	@test "$(origin VERSION)" = "command line" || { echo "uso: make promote VERSION=x.y.z"; exit 1; }
	@jq -e --arg tag "v$(VERSION)" 'if has($$tag) then error("\($$tag) bloqueada: \(.[$$tag])") else true end' \
		.github/blocked-releases.json >/dev/null
	@gh release view v$(VERSION) --repo $(REPO) >/dev/null || { echo "rode antes: make release VERSION=$(VERSION)"; exit 1; }
	@# Trava: a versão passou $(SOAK) horas no canal de teste e não tem falha aberta no Sentry. FORCE=1 libera mesmo assim.
	@[ -n "$(FORCE)" ] || { \
		published=$$(gh release view v$(VERSION) --repo $(REPO) --json publishedAt -q .publishedAt) || exit 1; \
		hours=$$(( ($$(date +%s) - $$(date -juf %Y-%m-%dT%H:%M:%SZ "$$published" +%s)) / 3600 )); \
		[ $$hours -ge $(SOAK) ] || { echo "Foca $(VERSION) está há $${hours}h no canal de teste; o mínimo é $(SOAK)h."; \
			echo "Correção urgente, de propósito: make promote VERSION=$(VERSION) FORCE=1"; exit 1; }; \
		release="app.foca.Foca@$(VERSION)+$$(git show v$(VERSION):Info.plist | plutil -extract CFBundleVersion raw -o - -)"; \
		json=$$(sentry issue list 4512562273255424/foca --query "is:unresolved release:$$release" --period 90d --json --fields shortId,title) \
			&& issues=$$(printf '%s' "$$json" | jq -r '.data[] | "  \(.shortId)  \(.title)"') \
			|| { echo "Não deu para ler o Sentry (sentry auth login). Para liberar sem conferir: FORCE=1"; exit 1; }; \
		[ -z "$$issues" ] || { echo "Falhas abertas no Sentry em $$release:"; echo "$$issues"; \
			echo "Resolva ou ignore no Sentry, ou libere mesmo assim: make promote VERSION=$(VERSION) FORCE=1"; exit 1; }; \
		echo "Trava ok: $${hours}h no canal de teste e nenhuma falha aberta em $$release."; }
	gh release edit v$(VERSION) --repo $(REPO) --prerelease=false --latest
	@# O changelog da versão aparece no site junto com a liberação.
	sed -i '' 's|<section class="versao" id="v$(VERSION)" hidden>|<section class="versao" id="v$(VERSION)">|' $(CHANGELOG)
	git diff --quiet -- $(CHANGELOG) || git commit -m "Changelog da $(VERSION) no ar" -- $(CHANGELOG)
	git push origin HEAD v$(VERSION)

# O que vai para dentro do app: com mudança sem commit aqui, o `make release` não sai (a tag tem de ser o app montado).
APP_FILES = Sources Info.plist Package.swift Package.resolved Localizable.xcstrings Foca.icon Debug.entitlements Foca.entitlements \
	Makefile docs/comando-foca.md docs/licencas-jxl.txt design/agentes design/dmg.svg design/dmg.dsstore

clean:
	rm -rf .build build
