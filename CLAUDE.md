# AstroCam iOS — guia técnico

App nativo SwiftUI + AVFoundation para astrofotografia com iPhone no telescópio. Sucessor do PWA (`~/Documents/astrocam`).

## Comandos
- `make check` — portão: testa a lógica pura (`CameraMath.swift`) no Mac, sem Xcode.
- `make gen` — gera `AstroCam.xcodeproj` a partir de `project.yml` (XcodeGen; o .xcodeproj não vai pro git).
- `make build` — compila para iPhone sem assinar. `make install` — assina, instala e abre no iPhone conectado.
- Assinatura: `Config/Local.xcconfig` (fora do git) com `DEVELOPMENT_TEAM = <Team ID>`.

## Estrutura
- `AstroCam/CameraController.swift` — sessão, lentes físicas, ajustes manuais, fotos, medidores, diagnóstico.
- `AstroCam/CameraMath.swift` — funções puras (clamp, escala log, histograma, nitidez). Testes em `Tests/main.swift`.
- `AstroCam/ContentView.swift` — UI. `AstroCam/Views.swift` — preview, histograma, retícula, slider log, diagnóstico.

## Armadilhas
- Valor fora da faixa em exposição/ISO/foco/WB = NSException (crash, não capturável). Sempre limitar via `CameraMath`
  e, para tempo, comparar em `CMTime` com min/max do `activeFormat`.
- Só tipos físicos na DiscoverySession (wide/ultra/tele); nunca Dual/Triple (trocam de lente sozinhos).
- `videoZoomFactor` do dispositivo fica em 1; o zoom da tela é só visual (`scaleEffect`). Mantém RAW viável na fase 2.
- Lente nova = faixas novas: reaplicar ajustes já limitados (feito em `attach`).
- Swift 5 (sem concorrência estrita); estado da sessão só na fila `astrocam.session`.
- iPhone em iOS 27.2 → Xcode 27.2 (exige macOS 26.6+). Conta gratuita: app expira em 7 dias.
