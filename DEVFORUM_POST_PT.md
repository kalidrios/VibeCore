# Framework Para VibeCoders — VibeCore (Trove, Streamable, Signal em Luau Puro, TableUtil, Rng & Buffers/Zstd)

Por melhor que a IA seja, ela só vai fazer o que você pedir — e por mais crítico que você seja, **você não sabe o que não sabe**.

Então desenvolvi o **VibeCore**: um framework enxuto, **zero dependências**, pronto para jogar em `ReplicatedStorage` e usar em **qualquer jogo no Roblox** — seja um *Grow a Garden*, um simulador, um obby ou um jogo de guerra — para **evitar memory leaks, eliminar bugs de `StreamingEnabled`, economizar espaço na DataStore e cortar picos de rede/ping** (principalmente no mobile).

---

### Por que isso existe?

Quando você desenvolve rápido (com IA ou solo), os piores problemas não aparecem no dia 1 — eles aparecem quando o jogo escala:

* **Memory Leaks:** conexões (`Connect`), tweens e threads ficam vivos depois que uma UI fecha ou um NPC morre.
* **`StreamingEnabled` travando scripts:** `WaitForChild` bloqueia indefinidamente ou deixa referências órfãs quando o mapa carrega/descarrega.
* **Armadilha do `BindableEvent`:** disparar tabelas via `BindableEvent` faz deep-copy de tudo e arranca metatables.
* **`deepClone` duplicado em 15 scripts:** cada arquivo com uma versão diferente, sem proteção contra referência cíclica.
* **Payloads gigantes na rede e na DataStore:** mandar inventários, plots ou estados de combate como tabelas cruas gera picos de banda e engasgos no celular/4G.
* **`math.random()` global e sorteios bugados:** IA adora gerar `math.random()` compartilhado e contas quebradas de probabilidade para ovos/lootboxes.

O **VibeCore** resolve os 6 problemas com **um único `require`**.

---

### Instalação (10 segundos)

* **GitHub:** https://github.com/kalidrios/VibeCore
* **Roblox Model:** `<COLE_O_LINK_DO_MODEL_AQUI>`

Jogue o `ModuleScript` **`VibeCore`** em `ReplicatedStorage` e dê `require` de qualquer script (Servidor ou Cliente):

```luau
local VibeCore = require(game.ReplicatedStorage.VibeCore)
```

---

### O que vem dentro

1. **`VibeCore.Trove`** — Cleanup determinístico em ordem LIFO (`RBXScriptConnection`, `TweenBase`, `Instance`, `function`, `thread`, tabelas, `BindToRenderStep`, `AttachToInstance`, `Once`, `Extend`, `Remove`). Cada callback roda protegido por `pcall` para que um erro isolado nunca trave `IsCleaning` nem impeça a limpeza do restante.
2. **`VibeCore.Streamable`** — `Observe` e `ObserveAll` compatíveis com `StreamingEnabled` (com `RequirePrimaryPart`, deduplicação automática de nomes repetidos e limpeza automática se o pai for destruído).
3. **`VibeCore.Signal`** — Signal em **Luau puro** com reciclagem de coroutines (zero `BindableEvent`, zero deep-copy, preserva metatables). Funciona tanto instanciado (`Signal.New()`) quanto como barramento nomeado (`Connect`, `Once`, `Wait`, `Fire`, `Destroy`).
4. **`VibeCore.TableUtil`** — `DeepCopy` (com proteção cíclica `Seen`), `ShallowCopy`, `DeepEquals` (`IgnoredKeys`), `Reconcile` recursivo, `Filter`, `Map`, `Keys`, `Values` e `Shuffle` (Fisher-Yates com `Random.new()` isolado).
5. **`VibeCore.Codec`** — Dois modos no mesmo módulo:
   * **Compressão automática (`Zstd`) com proteção contra Zip-Bomb:** `Pack`/`Unpack` (RemoteEvents, tabelas aninhadas ou planas `>= 512 B`) e `EncodeBase64`/`DecodeBase64` (DataStore), validando `GetDecompressedBufferSize` (limite padrão `2 MiB`) antes de descomprimir.
   * **Cursor binário (`NewWriter()` / `NewReader(buf)`):** para jogos de guerra/FPS/ação (`WriteU8/I16/U32/F32/Bool/String UTF-8/Vector3/Color3/CFrame`) sem precisar calcular offsets de byte na mão.
6. **`VibeCore.Rng`** — Wrapper de `Random.new()` isolado (entropia de 64 bits do sistema operacional) para nunca usar `math.random()` global em economia/ovos/drops. Inclui `Rng.New(seed?)`, `Int`, `Float`, `Chance(percent)` (aceita decimais como `0.25%`), `Pick(lista)` e `Weighted(tabela)` (funciona com arrays `{ Weight = ... }` e dicionários `{ Common = 70, Secret = 0.5 }`).

---

### Benchmarks reais no Studio (`Zstd`, nível 1)

Medido no Roblox Studio com dados **aleatórios e variados** (sem clones idênticos):

| Payload | JSON bruto | `VibeCore.Codec` (`Zstd`) | Economia |
| :--- | :---: | :---: | :---: |
| **Inventário de 200 pets variados** | `32.706 B` | **`5.508 B`** | **-83,2%** |
| **Plot de 300 plantas (*Grow a Garden*)** | `24.199 B` | **`3.720 B`** | **-84,6%** |
| **Index plano com 250 chaves** | `5.143 B` | **`578 B`** | **-88,8%** |
| **Pacote binário de combate** (`U8`+`I16`+`U32`+`F32`+`Bool`+String UTF-8+`Vector3`+`Color3`+`CFrame`) | — | **`63 B` no total** | — |

---

### Transparência: o que resolve (e o que NÃO resolve)

* **Ping físico:** nenhum `buffer` reduz a distância física até o servidor do Roblox — o que o `Codec` elimina são **picos de banda e engasgos de rede** (principalmente no 4G/mobile).
* **DataStore:** o limite é **4 MB por chave**. Se o seu save tem ~20 KB (< 1% do limite), deixe sem compressão para facilitar debug. Use `EncodeBase64` quando salvar **construções grandes, plots, grids ou inventários gigantes**.

---

### Créditos e Inspiração
Inspirado em padrões consagrados da comunidade Roblox: **RbxUtil (Sleitnick)** (`Trove`, `Streamable`, `TableUtil`), **GoodSignal** (reciclagem de coroutines em Luau puro) e os vídeos do **@stewiepfing** ([canal no YouTube](https://www.youtube.com/@stewiepfing) — [Buffers & Serialization](https://www.youtube.com/watch?v=_2R2kzyw0bE) e [Your Roblox RNG Is Probably Predictable](https://www.youtube.com/watch?v=SyIpX2L-Hnk)) — reescrito do zero em um único pacote sem dependências.

* **X / Twitter:** https://x.com/kalidriosDev
* **Licença:** MIT — livre para uso comercial e não comercial.
