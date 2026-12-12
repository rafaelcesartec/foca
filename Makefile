# Dois apps no mesmo Mac: a Foca (Aurora) e o Foca que todo mundo instala (make release). A Aurora tem outra identidade
# (app.foca.Foca.dev), outro nome e outra pasta de gravações (Filmes/Foca Aurora): preferências, permissões e gravações
# não se misturam com o Foca instalado. Ela é o build local (make app, make run) e também um canal público (make aurora), que
# recebe a `main` antes de virar versão. Os para distribuir ficam numa pasta .noindex, que o Spotlight ignora.
# A Aurora para distribuir é montada com um nome sem espaço (o $(APP) vai sem aspas) e vira "Foca (Aurora).app" ao empacotar.
APP = $(if $(RELEASE),build/release.noindex/Foca.app,$(if $(AURORA),build/aurora.noindex/FocaAurora.app,build/FocaDev.app))
ID = app.foca.Foca$(if $(RELEASE),,.dev)
# Usa o certificado "Apple Development" do chaveiro, se existir. Sem ele a assinatura é ad-hoc
# e o macOS pede a permissão de gravação de tela de novo a cada build.
SIGN ?= $(or $(shell security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development[^"]*\)".*/\1/p' | head -1),-)
# Ad-hoc, o macOS identifica o app pelo hash do binário e esquece as permissões a cada build.
# shortcut: fixar só o bundle ID vale para qualquer binário com esse ID; com certificado não é usado.
ADHOC_REQ = $(if $(filter -,$(SIGN)),-r='designated => identifier "$(ID)"')
# O número do build só cresce: a Aurora instalada compara por ele. O histórico recomeçou do zero ao abrir o código
# (02/12/2026), no build 346, e os commits novos contam a partir daí.
BUILD = $(shell echo $$(( $$(git rev-list --count HEAD) + 346 )))

.PHONY: app icon banner run clean cli strings release publish promote aurora aurora-publish aurora-files

# UNIVERSAL=1 compila para Apple Silicon e Intel (o `make release` usa); no dia a dia, só a arquitetura deste Mac, mais rápido.
ARCHS = $(if $(UNIVERSAL),--arch arm64 --arch x86_64)
BIN = $(if $(UNIVERSAL),.build/out/Products/Release/Foca,.build/release/Foca)

app:
	# O hook versionado (.githooks/pre-push publica a Aurora a cada push na main) só vale com esta configuração do repositório.
	$(if $(RELEASE)$(AURORA),,git config core.hooksPath .githooks)
	swift build -c release $(ARCHS)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	# Apaga antes de copiar: o Foca aberto segue com o arquivo dele, e copiar por cima o derrubaria.
	rm -f $(APP)/Contents/MacOS/Foca
	cp $(BIN) $(APP)/Contents/MacOS/Foca
	# Os símbolos do build distribuído ficam ao lado do app: o Sentry precisa deles para mostrar função e linha nos relatórios.
	$(if $(RELEASE)$(AURORA),ditto $(BIN).dSYM $(dir $(APP))Foca.dSYM)
	cp Info.plist $(APP)/Contents/Info.plist
	# Na tela a Aurora se chama "Foca (Aurora)": no menu pelo CFBundleName. No Dock e no Finder, a distribuída pelo nome do arquivo;
	# a local (FocaDev.app) pelo InfoPlist.strings de cada idioma (escrito mais abaixo), que o macOS só aceita com
	# LSHasLocalizedDisplayName e o CFBundleDisplayName igual ao nome do arquivo.
	# FocaUpdates diz de onde o app se atualiza (UpdateChannel); o build local não tem a chave e nunca se atualiza.
	# A distribuída leva o BUILD, que só cresce: é por ele que a Aurora sabe que há uma nova.
	$(if $(RELEASE),/usr/libexec/PlistBuddy -c 'Add :FocaUpdates string stable' $(APP)/Contents/Info.plist,/usr/libexec/PlistBuddy \
		-c 'Set :CFBundleIdentifier $(ID)' -c 'Set :CFBundleName "Foca (Aurora)"' -c 'Add :FocaLibraryName string "Foca Aurora"' \
		$(if $(AURORA),-c 'Add :CFBundleDisplayName string "Foca (Aurora)"' -c 'Add :FocaUpdates string aurora' \
			-c "Set :CFBundleVersion $(BUILD)", \
			-c 'Add :CFBundleDisplayName string "$(basename $(notdir $(APP)))"' -c 'Add :LSHasLocalizedDisplayName bool true') \
		$(APP)/Contents/Info.plist)
	# A hora do build vai só no Info.plist do app montado; o `make aurora` a copia para o FocaAurora.json.
	/usr/libexec/PlistBuddy -c "Set :FocaBuildDate $$(date +%s)" $(APP)/Contents/Info.plist 2>/dev/null \
		|| /usr/libexec/PlistBuddy -c "Add :FocaBuildDate integer $$(date +%s)" $(APP)/Contents/Info.plist
	# O guia do comando foca vai junto: o chat do editor passa ele para o agente.
	cp docs/comando-foca.md $(APP)/Contents/Resources/comando-foca.md
	cp design/agentes/clawd.svg design/agentes/codex.svg $(APP)/Contents/Resources/
	# Os textos traduzidos viram os .lproj do app. O português é a chave: o pt-BR.lproj vazio faz o Mac em português
	# ficar com ela; sem a pasta, o Bundle cai no inglês (CFBundleDevelopmentRegion).
	xcrun xcstringstool compile Localizable.xcstrings -o $(APP)/Contents/Resources
	mkdir -p $(APP)/Contents/Resources/pt-BR.lproj
	touch $(APP)/Contents/Resources/pt-BR.lproj/Localizable.strings
	$(if $(RELEASE)$(AURORA),,for l in $(APP)/Contents/Resources/*.lproj; do \
		printf '"CFBundleDisplayName" = "Foca (Aurora)";\n"CFBundleName" = "Foca (Aurora)";\n' > $$l/InfoPlist.strings; done)
	# A Aurora tem ícone próprio (FocaDev.icon: a foca numa noite com aurora), para não ser confundida com o Foca instalado
	# no Dock e no ⌘Tab. Entra com o nome Foca.icon: o actool e o Info.plist procuram o ícone por esse nome.
	$(if $(RELEASE),,rm -rf build/dev && mkdir -p build/dev && cp -R FocaDev.icon build/dev/Foca.icon)
	# Compila o ícone com as versões clara e escura (Assets.car) e o .icns dos macOS antigos. Exige o Xcode.
	xcrun actool $(if $(RELEASE),Foca.icon,build/dev/Foca.icon) \
		--compile $(APP)/Contents/Resources --app-icon Foca --platform macosx \
		--minimum-deployment-target 15.0 --output-partial-info-plist build/icon.plist >/dev/null
	# Só no build local (fora do RELEASE e do AURORA), deixa o leaks e o Instruments lerem o Foca aberto (memória, quem segura o quê).
	# Com Developer ID, o runtime protegido que a notarização exige; nele, câmera e microfone só funcionam pelo Foca.entitlements.
	codesign --force --sign "$(SIGN)" $(ADHOC_REQ) $(if $(RELEASE)$(AURORA),,--entitlements Debug.entitlements) \
		$(if $(RELEASE)$(AURORA),$(if $(filter-out -,$(SIGN)),--options runtime --timestamp --entitlements Foca.entitlements)) $(APP)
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

# Regenera as camadas do Foca.icon (versionadas) a partir do SVG. Só precisa rodar quando o desenho muda.
# O SVG é a foca do tema escuro; a do tema claro é o mesmo desenho com as cores trocadas, na ordem:
# pelo (topo, base), ponta da pata, olho e sombra.
# O sips é quem converte: o qlmanage pinta o fundo de branco em vez de deixar transparente.
icon:
	mkdir -p build Foca.icon/Assets
	sips -s format png design/foca.svg --out Foca.icon/Assets/foca-escura.png >/dev/null
	sed -e 's/#F6F8FC/#33446B/' -e 's/#C3CEDF/#141D33/' -e 's/#9DADC6/#3B4C73/' \
		-e 's/#14161C/#E6EEFF/' -e 's/opacity="0.35"/opacity="0.18"/' design/foca.svg > build/foca-clara.svg
	sips -s format png build/foca-clara.svg --out Foca.icon/Assets/foca-clara.png >/dev/null
	@# O ícone do Foca Dev: a mesma foca do tema escuro sobre o fundo de design/aurora.svg.
	mkdir -p FocaDev.icon/Assets
	cp Foca.icon/Assets/foca-escura.png FocaDev.icon/Assets/foca-escura.png
	sips -s format png design/aurora.svg --out FocaDev.icon/Assets/aurora.png >/dev/null

# A capa larga (design/banner.svg) em build/banner.png. Pelo Chrome porque o sips não carrega a fonte nem o ícone.
banner:
	mkdir -p build
	"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars --allow-file-access-from-files \
		--force-device-scale-factor=1 --window-size=3000,1000 --screenshot="$(CURDIR)/build/banner.png" "file://$(CURDIR)/design/banner.svg" 2>/dev/null

# Fecha o Foca Dev aberto antes de abrir: o `open` num app já aberto só traz a janela do build antigo para a frente.
# Pelo caminho do binário, para fechar só o Dev e nunca o Foca instalado, que pode estar gravando.
RUNNING = pgrep -f "$(CURDIR)/$(APP)/Contents/MacOS/Foca" >/dev/null
run: app
	@if $(RUNNING); then pkill -f "$(CURDIR)/$(APP)/Contents/MacOS/Foca"; while $(RUNNING); do sleep 0.1; done; fi
	open $(APP)

# Instala o comando `foca-aurora` no terminal: um link para o binário da Aurora local. O `foca` é o do Foca instalado.
cli: app
	mkdir -p $(HOME)/.local/bin
	ln -sf "$(CURDIR)/$(APP)/Contents/MacOS/Foca" $(HOME)/.local/bin/foca-aurora
	@# O guia do comando vira skill: o Claude Code e o Codex aprendem a usar o Foca em qualquer pasta.
	mkdir -p $(HOME)/.claude/skills/foca $(HOME)/.codex/skills/foca
	ln -sf "$(CURDIR)/docs/comando-foca.md" $(HOME)/.claude/skills/foca/SKILL.md
	ln -sf "$(CURDIR)/docs/comando-foca.md" $(HOME)/.codex/skills/foca/SKILL.md
	@echo "foca-aurora instalado em ~/.local/bin/foca-aurora (ponha ~/.local/bin no PATH se ainda não estiver) e skill foca no Claude Code e no Codex"

# A versão do Info.plist; `make release VERSION=x.y.z` a troca.
VERSION = $(shell /usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)

# Versão para baixar, em build/release.noindex: o Foca.dmg (o que a pessoa baixa no site) e o Foca.zip + SHA-256 (o que o
# Foca instalado baixa para se atualizar). Não publica nada: imprime os passos e deixa o `make publish` (depois de conferir)
# executar. Uso: make release VERSION=0.2.0
# São três passos: release monta, publish sobe como pré-lançamento (só o Foca no canal de teste vê: `SettingsKey.testChannel`)
# e promote libera o mesmo arquivo para todo mundo. O que foi testado é o que sai, sem compilar de novo.
# Com o certificado "Developer ID Application" no chaveiro, assina com ele e notariza o dmg (a Apple confere e devolve o
# ticket, grampeado no dmg e no app): o Foca abre de primeira no Mac dos outros. Uma vez, antes: guardar a senha de app
# (account.apple.com › Senhas de app) no chaveiro com
#   xcrun notarytool store-credentials foca --apple-id <e-mail da conta> --team-id <Team ID>
# Sem o certificado, ad-hoc como antes: na primeira abertura o macOS bloqueia e a pessoa libera em Ajustes › Privacidade e
# Segurança. As versões ad-hoc aceitam a assinada como atualização: o Updater e as permissões conferem só o identificador.
# Pelo SHA-1 e não pelo nome: o "é" do nome volta do chaveiro com outra codificação e o codesign não acha o certificado.
DEVID := $(shell security find-identity -v -p codesigning | awk '/"Developer ID Application/ { print $$2; exit }')
NOTARY = foca
COMMA = ,
# $(call notarize,app,dmg): assina o dmg e o notariza (uma notarização só vale também para o app de dentro), e grampeia o
# ticket nos dois; o stapler falha se a Apple recusou. O release e a Aurora usam.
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
# shortcut: os Foca 0.4.0 e as Aurora até o build 350 procuram atualização no repositório antigo, então cada versão sobe nos
# dois; tirar o OLD_REPO e apagar o foca-releases quando a 0.4.1 estiver no ar há algumas semanas.
OLD_REPO = rafaelcesartec/foca-releases
REL = build/release.noindex
# Envia ao Sentry os símbolos da versão montada: sem eles os relatórios de falha chegam só com endereços. Usa o login da CLI
# `sentry` deste Mac; se falhar só avisa, porque a publicação não depende disto e o dSYM fica na pasta para enviar depois.
# A organização vai pelo número, e não pelo nome: o nome (`foca-aurora`) pode ser trocado no painel, e o envio quebraria.
SENTRY = SENTRY_ORG=4512562273255424 SENTRY_PROJECT=foca sentry debug-files upload --type dsym
symbols = $(SENTRY) $(1)/Foca.dSYM || echo "Símbolos NÃO enviados ao Sentry. Rode: sentry auth login && $(SENTRY) $(1)/Foca.dSYM"
# Horas mínimas no canal de teste antes do `make promote` liberar a versão para todo mundo.
SOAK = 24
release:
	@test "$(origin VERSION)" = "command line" || { echo "uso: make release VERSION=x.y.z"; exit 1; }
	@test -n "$(DEVID)" || { echo "Sem o certificado Developer ID no chaveiro: o atualizador recusa app sem ele, então nada sai ad-hoc."; exit 1; }
	@# Trava: nada chega à estável sem ter saído antes na Aurora, ou seja, o app daqui é o da origin/main.
	@# shortcut: o Info.plist fica de fora porque um release que falhou já trocou a versão nele; muda pouco e à mão.
	@[ -n "$(FORCE)" ] || { git fetch -q origin main && test -z "$$(git status --porcelain -- $(AURORA_FILES) ':!Info.plist')" \
		&& git diff --quiet origin/main -- $(AURORA_FILES) ':!Info.plist'; } || { \
		echo "O app daqui ainda não saiu na Aurora: faça commit e git push (o push publica a Aurora) e deixe-a rodar antes de lançar."; \
		git diff --stat origin/main -- $(AURORA_FILES) ':!Info.plist'; git status --short -- $(AURORA_FILES) ':!Info.plist'; \
		echo "Correção urgente, de propósito: make release VERSION=$(VERSION) FORCE=1"; exit 1; }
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
	printf 'Foca %s\n\nDownload foca-$(VERSION).dmg, open it and drag Foca to Applications.%s See https://foca.rafaelcesar.com\n\nSHA-256 of Foca.zip: %s\n' \
		"$(VERSION)" "$(if $(DEVID),, The first time$(COMMA) macOS blocks it: open System Settings › Privacy & Security and click Open Anyway.)" \
		"$$(cat $(REL)/Foca.zip.sha256)" > $(REL)/notes.md
	printf '%s\n' 'set -e' \
		'git add Info.plist' \
		'git commit -m "Foca $(VERSION)"' \
		'git tag v$(VERSION)' \
		'git push origin v$(VERSION)' \
		'gh release create v$(VERSION) $(REL)/foca-$(VERSION).dmg $(REL)/Foca.dmg $(REL)/Foca.zip $(REL)/Foca.zip.sha256 --repo $(REPO) --verify-tag --prerelease --title "Foca $(VERSION)" --notes-file $(REL)/notes.md' \
		'gh release create v$(VERSION) $(REL)/Foca.dmg $(REL)/Foca.zip $(REL)/Foca.zip.sha256 --repo $(OLD_REPO) --target main --prerelease --title "Foca $(VERSION)" --notes-file $(REL)/notes.md' > $(REL)/publish.sh
	@echo "\n$(REL)/Foca.dmg pronto ($$(lipo -archs $(REL)/Foca.app/Contents/MacOS/Foca), $(if $(DEVID),notarizado,ad-hoc SEM notarização)). Para subir como teste, confira e rode 'make publish VERSION=$(VERSION)', que executa:\n"
	@cat $(REL)/publish.sh

# Executa os passos que o `make release` imprimiu: a tag no código, enviada sozinha (a Release precisa dela no GitHub; a main
# só vai no `make promote`), e a Release de pré-lançamento com o dmg e o zip. Só para a versão já montada.
publish:
	@test "$$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)" = "$(VERSION)" -a -f $(REL)/publish.sh \
		|| { echo "rode antes: make release VERSION=$(VERSION)"; exit 1; }
	sh $(REL)/publish.sh
	@$(call symbols,$(REL))
	@echo "\nFoca $(VERSION) no ar só para o canal de teste (uma vez: defaults write app.foca.Foca testChannel -bool true)."
	@echo "Deu certo: make promote VERSION=$(VERSION)"
	@echo "Deu errado: gh release delete v$(VERSION) --repo $(REPO) --cleanup-tag --yes (e --repo $(OLD_REPO)), git tag -d v$(VERSION), conserte e lance a versão seguinte."

# Libera para todo mundo a versão que o `make publish` subiu: envia o código e a tag (o site publica o changelog) e tira a
# marca de pré-lançamento. O envio vem antes: se ele falha, nada foi liberado.
promote:
	@test "$(origin VERSION)" = "command line" || { echo "uso: make promote VERSION=x.y.z"; exit 1; }
	@gh release view v$(VERSION) --repo $(REPO) >/dev/null || { echo "rode antes: make publish VERSION=$(VERSION)"; exit 1; }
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
	git push origin HEAD v$(VERSION)
	gh release edit v$(VERSION) --repo $(REPO) --prerelease=false --latest
	gh release edit v$(VERSION) --repo $(OLD_REPO) --prerelease=false --latest

# A Aurora para distribuir, em build/aurora.noindex: o FocaAurora.dmg (o que a pessoa baixa no site), o FocaAurora.zip (o que a
# Aurora instalada baixa para se atualizar) e o FocaAurora.json (build, versão, commit, data e SHA-256 do zip, que ela lê).
# Assinada e notarizada como o release (ou ad-hoc sem o Developer ID), sem o Debug.entitlements. Não publica: o `make aurora-publish` envia; o .githooks/pre-push roda os dois.
AUR = build/aurora.noindex
# O que vai para dentro do app: mudar isto muda a Aurora (o pre-push lê a lista com `make -s aurora-files`).
AURORA_FILES = Sources Info.plist Package.swift Localizable.xcstrings Foca.icon FocaDev.icon Debug.entitlements Foca.entitlements Makefile \
	docs/comando-foca.md design/agentes design/dmg-aurora.svg design/dmg-aurora.dsstore
aurora-files:
	@echo $(AURORA_FILES)
aurora:
	@# O publicado tem de ser exatamente o commit: o json diz qual.
	@test -n "$(DEVID)" || { echo "Sem o certificado Developer ID no chaveiro: o atualizador recusa app sem ele, então nada sai ad-hoc."; exit 1; }
	@test -z "$$(git status --porcelain -- $(AURORA_FILES))" \
		|| { echo "A Aurora sai do commit: faça commit ou descarte as mudanças antes de montar:"; git status --short -- $(AURORA_FILES); exit 1; }
	swift test
	rm -rf $(AUR); mkdir -p $(AUR)
	$(MAKE) app UNIVERSAL=1 AURORA=1 SIGN="$(or $(DEVID),-)"
	mv $(AUR)/FocaAurora.app "$(AUR)/Foca (Aurora).app"
	mkdir -p $(AUR)/dmg
	ditto "$(AUR)/Foca (Aurora).app" "$(AUR)/dmg/Foca (Aurora).app"
	ln -s /Applications $(AUR)/dmg/Applications
	$(call dmg,$(AUR)/dmg,Foca (Aurora),dmg-aurora,$(AUR)/FocaAurora.dmg)
	$(call notarize,$(AUR)/Foca (Aurora).app,$(AUR)/FocaAurora.dmg)
	@# O zip depois do stapler: a atualização leva o app com o ticket.
	ditto -c -k --sequesterRsrc --keepParent "$(AUR)/Foca (Aurora).app" $(AUR)/FocaAurora.zip
	@# Build e data saem do Info.plist do app montado: são os números que a Aurora instalada compara.
	info="$(AUR)/Foca (Aurora).app/Contents/Info.plist"; printf '{"build": %s, "version": "%s", "commit": "%s", "date": %s, "sha256": "%s"}\n' \
		"$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$$info")" "$(VERSION)" "$$(git rev-parse --short HEAD)" \
		"$$(/usr/libexec/PlistBuddy -c 'Print :FocaBuildDate' "$$info")" "$$(shasum -a 256 $(AUR)/FocaAurora.zip | cut -d' ' -f1)" > $(AUR)/FocaAurora.json
	@# O mesmo dmg com versão e build no nome (as builds seguidas têm a mesma versão): é o que o botão do site baixa.
	cp $(AUR)/FocaAurora.dmg $(AUR)/foca-aurora-$(VERSION)-$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$(AUR)/Foca (Aurora).app/Contents/Info.plist").dmg
	@echo "\n$(AUR)/FocaAurora.dmg pronto ($$(lipo -archs "$(AUR)/Foca (Aurora).app/Contents/MacOS/Foca")): $$(cat $(AUR)/FocaAurora.json)"

# Envia a Aurora que o `make aurora` montou para a Release fixa `aurora-latest` (pré-lançamento, para nunca virar a `latest` do
# Foca; não `aurora`, que é o nome da branch): os endereços não mudam, .../releases/download/aurora-latest/FocaAurora.dmg (e .zip,
# .json). Se o build publicado já é este, não faz nada. O json sobe por último: a Aurora instalada nunca lê um json que aponta
# para um zip que ainda não subiu. Sobe também na Release `aurora` do OLD_REPO, onde as Aurora antigas procuram.
AURORA_TAG = aurora-latest
AURORA_URL = https://github.com/$(REPO)/releases/download/$(AURORA_TAG)
aurora-publish:
	@test -f $(AUR)/FocaAurora.json || { echo "rode antes: make aurora"; exit 1; }
	@grep -q '"commit": "'"$$(git rev-parse --short HEAD)"'"' $(AUR)/FocaAurora.json \
		|| { echo "A Aurora montada não é a deste commit: rode make aurora de novo."; exit 1; }
	@build() { sed -n 's/.*"build": *\([0-9]*\).*/\1/p'; }; \
		if [ "$$(curl -fsL $(AURORA_URL)/FocaAurora.json | build)" = "$$(build < $(AUR)/FocaAurora.json)" ]; then \
			echo "A Aurora deste commit já está publicada."; exit 0; fi; \
		set -e; \
		for target in "$(REPO) $(AURORA_TAG)" "$(OLD_REPO) aurora"; do set -- $$target; \
			gh release view $$2 --repo $$1 >/dev/null 2>&1 || gh release create $$2 --repo $$1 --target main --prerelease \
				--title "Foca (Aurora)" --notes "Foca (Aurora): the latest from main, before it becomes a release. Download FocaAurora.dmg."; \
			gh release upload $$2 --repo $$1 --clobber $(AUR)/FocaAurora.dmg $(AUR)/FocaAurora.zip; \
			gh release upload $$2 --repo $$1 --clobber $(AUR)/FocaAurora.json; \
		done; \
		novo=$$(basename $(AUR)/foca-aurora-*.dmg); \
		gh release upload $(AURORA_TAG) --repo $(REPO) --clobber $(AUR)/$$novo; \
		gh release view $(AURORA_TAG) --repo $(REPO) --json assets -q '.assets[].name' | grep '^foca-aurora-.*\.dmg$$' | grep -vx "$$novo" \
			| while read -r velho; do gh release delete-asset $(AURORA_TAG) "$$velho" --repo $(REPO) --yes; done; \
		echo "Aurora $$(build < $(AUR)/FocaAurora.json) publicada."
	@$(call symbols,$(AUR))

clean:
	rm -rf .build build
