# AstroCam iOS — handover

## Objetivo
App nativo para fotografar pelo telescópio com controles que o Safari não dá (exposição, ISO, foco, WB, RAW).
Decisão (2026-12-26): migrar do PWA para nativo; PWA segue no ar como reserva.

## Fases
1. **Câmera (compilada e instalada no iPhone em 2026-12-26; falta teste noturno):** lente física travada, exposição/ISO manuais (slider log, faixas reais),
   formato de exposição mais longa, foco manual com ajuste fino e posição salva por lente, WB por temperatura/matiz,
   histograma, nitidez, lupa 1:1, retícula, modo vermelho, tela acesa, disparo por volume/timer, sequência de N fotos
   com intervalo, salvar HEIC no Fotos, diagnóstico por lente (faixas, formatos, RAW/ProRAW).
2. Captura RAW/DNG, dark frames, exportar para Arquivos. Antes: confirmar se RAW exige zoom 1 e se 48 MP sai em Bayer RAW ou só ProRAW.
3. Empilhamento e tratamento no aparelho (portar `stacker.js`/`process.js` do PWA, Accelerate/Metal).
4. Lucky imaging de vídeo, FITS/TIFF.

## Critérios de aceite da fase 1
- Compila sem avisos graves e instala no iPhone.
- Seletor mostra só lentes físicas; trocar de lente não muda sozinho.
- Exposição/ISO manuais alteram o preview e a foto salva (ver metadados no Fotos).
- Foco travado não "caça"; posição volta ao reabrir.
- Botão de volume dispara; sequência de 10 fotos salva 10 fotos.

## Nomes dos astros (2026-12-26)
Modo por sensores implementado (Sonnet) e dados (Haiku); compilado e instalado. Falta conferir no céu se os rótulos caem a poucos graus. Plate solving (modo pela foto) fica para depois.

## Estado / próximos passos
- Xcode 27.3 instalado; Personal Team (conta gratuita, app expira em 7 dias → `make install` de novo).
- Próximo: teste noturno dos critérios acima + ler o Diagnóstico (faixas reais, RAW/ProRAW) para planejar a fase 2.
