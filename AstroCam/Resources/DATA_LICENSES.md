# Licenças e procedência dos dados

Todos os arquivos são JSON compacto em UTF-8, gerados a partir das fontes abaixo por scripts Python (biblioteca padrão). Nenhum dado foi digitado à mão, exceto os nomes populares/constelações em português, indicados abaixo.

## stars.json
- **Fonte:** HYG Database v4.1 — https://github.com/astronexus/HYG-Database (arquivo `hyg/CURRENT/hygdata_v41.csv`). O projeto informa que foi migrado para https://codeberg.org/astronexus/hyg.
- **Licença (declarada na fonte):** CC BY-SA 4.0 — arquivo `LICENSE` do repositório (texto "This work is licensed under a Creative Commons Attribution-ShareAlike 4.0 International License"). A API do GitHub não reconhece a licença (aparece como NOASSERTION), por isso a verificação é pelo texto do arquivo.
- **Transformação:** removido o Sol (id 0); mantidas estrelas com magnitude ≤ 4.5; `ra` convertida de horas para graus (×15) e normalizada em 0–360; `ra`/`dec` arredondados a 4 casas, `m` a 2 casas; `n` = campo `proper`, com grafia em português para alguns nomes consagrados (Sírius, Aldebarã, Capela, Prócion, Pólux, Régulo); sem nome = `null`. Polaris veio como "Polaris" (sem mudança).
- **Resultado:** 925 estrelas, 288 com nome próprio.

## messier.json
- **Fonte:** OpenNGC — https://github.com/mattiaverga/OpenNGC (arquivos `database_files/NGC.csv` e `database_files/addendum.csv`).
- **Licença (declarada na fonte):** CC BY-SA 4.0 — README do projeto ("OpenNGC is released under CC-BY-SA-4.0 license").
- **Transformação:** selecionadas as linhas com coluna `M`; M101 usa a entrada NGC 5457 (a linha "Dup" de M102 foi descartada); M102 não tem entrada primária no OpenNGC, então usei NGC 5866 (identificação tradicional, fallback do script); coordenadas hh:mm:ss → graus, dd:mm:ss → graus; `m` = V-Mag.
- **Nomes populares (`n`):** escritos por mim a partir de uso comum em português, não copiados de uma fonte; os demais ficaram `null`.
- **Resultado:** 110 objetos; 23 com nome; M35 sem magnitude visual no OpenNGC (`m` = null).

## constellations.json
- **Fonte das posições:** derivada das estrelas da HYG v4.1 (ver acima), campo `con`.
- **Licença:** CC BY-SA 4.0 (herdada da HYG).
- **Transformação:** o centro de cada constelação é a média vetorial (média circular, trata o 0h/24h) das estrelas com magnitude ≤ 4.5 da constelação; para Mesa e Microscópio (sem estrelas ≤ 4.5 na HYG), usei estrelas até magnitude 6.5. Portanto é um ponto aproximado para rótulo, não o centro oficial IAU.
- **Abreviações:** as da HYG/IAU (3 letras).
- **Nomes em português (`n`):** escritos por mim a partir de uso comum; não copiados de uma fonte.
- **Resultado:** 88 constelações.

## Ponto de atenção (licença)
Os três arquivos são **derivados de dados CC BY-SA 4.0**. Pela cláusula share-alike, a distribuição dos JSON (e de um app que os inclua) precisa ser sob CC BY-SA 4.0 com atribuição às fontes acima. Não é compatível com um app proprietário sem essa condição. Confirmar com o titular do projeto antes de publicar.
