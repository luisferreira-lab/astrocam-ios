# Portão de validação e build. DEVELOPER_DIR dispensa trocar o xcode-select global.
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer
.PHONY: check gen build install
check:            ## testa a lógica pura no Mac (não precisa de Xcode)
	@mkdir -p build && DEVELOPER_DIR= swiftc -O AstroCam/CameraMath.swift AstroCam/SkyMath.swift Tests/main.swift -o build/mathtests && ./build/mathtests
gen:              ## gera AstroCam.xcodeproj a partir de project.yml
	xcodegen generate
build: check gen  ## compila para iPhone sem assinar
	xcodebuild -project AstroCam.xcodeproj -scheme AstroCam -destination 'generic/platform=iOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build | tail -5
install: check gen ## compila assinado e instala no iPhone conectado
	bash tools/install.sh
