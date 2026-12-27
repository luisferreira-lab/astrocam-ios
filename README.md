<img src="AstroCam/Assets.xcassets/AppIcon.appiconset/icon-1024.png" width="160">

# AstroCam

App para fotografar pelo telescópio com o iPhone, com a lente travada (sem a troca automática de lentes da câmera nativa) e controles manuais.

## Recursos

- **Lente física travada:** Principal, Ultra-angular ou Teleobjetiva. Só lentes físicas, sem câmeras virtuais; trocar de lente não muda sozinho.
- **Exposição e ISO manuais:** com as faixas reais do sensor de cada lente, em escala logarítmica.
- **Exposição mais longa:** usa o formato de exposição longa que a lente suporta.
- **Foco manual:** com ajuste fino e posição salva por lente.
- **Balanço de branco:** ajuste por temperatura e matiz.
- **Histograma** para ajustar a exposição sem saturar.
- **Medidor de nitidez** para focar.
- **Lupa de foco 1:1** na região central.
- **Retícula** de apoio para centralizar o alvo.
- **Modo noturno vermelho** para preservar a visão noturna.
- **Tela sempre acesa** durante o uso.
- **Disparo** pelo botão de volume ou com timer.
- **Sequência de N fotos** com intervalo entre elas.
- **Fotos em resolução máxima** da lente, salvas no app Fotos.
- **Tela de diagnóstico** com as faixas e formatos suportados por cada lente.
- **Nomes dos astros** (liga/desliga): estrelas, planetas, Lua, objetos Messier e constelações sobre a imagem, posicionados por GPS, bússola e giroscópio. A precisão é de alguns graus: serve para o celular apontado ao céu, não para a ocular do telescópio.

## Prints

Em breve.

## Requisitos

- iPhone com iOS 18 ou superior.
- Mac com Xcode 27 ou superior (macOS 26.6 ou superior).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`.

## Como compilar

1. Verifique o código sem Xcode (testes da lógica pura):

   ```sh
   make check
   ```

2. Gere o projeto do Xcode a partir do `project.yml`:

   ```sh
   make gen
   ```

3. Crie o arquivo `Config/Local.xcconfig` (fora do git) com o seu Team ID:

   ```
   DEVELOPMENT_TEAM = SEU_TEAM_ID
   ```

4. Com o iPhone pareado ao Mac (cabo ou Wi-Fi), compile, assine e instale:

   ```sh
   make install
   ```

Com Apple ID gratuito, o app expira em 7 dias. O `tools/renew.sh --setup` agenda, no Mac, a renovação automática a cada 6 dias.

## Roteiro

- **Fase 2:** captura RAW/DNG e dark frames.
- **Fase 3:** empilhamento e tratamento de imagens no próprio aparelho.

## Licença

Código: MIT. Veja [LICENSE](LICENSE).

Dados astronômicos em `AstroCam/Resources/` (derivados do [HYG Database](https://codeberg.org/astronexus/hyg) e do [OpenNGC](https://github.com/mattiaverga/OpenNGC)): CC BY-SA 4.0. Fontes e transformações em [DATA_LICENSES.md](AstroCam/Resources/DATA_LICENSES.md).
