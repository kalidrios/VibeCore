# VibeCore — A Zero-Dependency Framework for VibeCoders (Trove, Streamable, Pure-Luau Signal, TableUtil, Rng & Buffers/Zstd)

No matter how good AI is, it will only do what you ask it to do — and no matter how critical you are, **you don't know what you don't know**.

So I built **VibeCore**: a lightweight, **zero-dependency** Luau toolkit you drop straight into `ReplicatedStorage` and use in **any Roblox game** — whether it's a *Grow a Garden*, a simulator, an obby, or a combat/war game — to **prevent memory leaks, eliminate `StreamingEnabled` bugs, cut network bandwidth spikes, and shrink huge DataStore blobs**.

---

### Why does this exist?

When you build fast (with AI or solo), the hardest bugs don't show up on day one — they hit when real players join:

* **Memory Leaks:** Connections, tweens, and threads stay alive after a UI closes or an NPC dies.
* **`StreamingEnabled` Stalls:** Blocking `WaitForChild` calls hang forever or leave dangling references when the map streams in and out.
* **`BindableEvent` Traps:** Passing tables through `BindableEvent` deep-copies every table and strips metatables.
* **Copy-Pasted Table Helpers:** Ten slightly different `deepClone` functions scattered across scripts — none of them safe against cyclic references.
* **Bloated Network & DataStore Payloads:** Sending large inventories, plots, or frequent combat states as raw tables eats mobile/4G bandwidth and causes network spikes.
* **Shared Global `math.random()` & Broken Gacha Math:** AI tools love generating `math.random()` and buggy `<=` rarity rolls for eggs/lootboxes.

**VibeCore** solves all six with **one `require`**.

---

### Installation (10 seconds)

* **GitHub:** https://github.com/kalidrios/VibeCore
* **Roblox Model:** `<PASTE_ROBLOX_MODEL_LINK_HERE>`

Drop **`VibeCore`** into `ReplicatedStorage` and require it anywhere (Server or Client):

```luau
local VibeCore = require(game.ReplicatedStorage.VibeCore)
```

No Rojo required. No external packages. Works out of the box.

---

### What's inside

#### 1. `VibeCore.Trove` — Deterministic LIFO Cleanup
Kills memory leaks in UIs, prompts, cutscenes, weapons, and VFX.
* Auto-resolves cleanup by type: `RBXScriptConnection` (`:Disconnect()`), `TweenBase` (`:Cancel()`), `Instance` (`:Destroy()`), `function`, `thread` (`task.cancel`), and tables (`:Clean`/`:Destroy`/`:Disconnect`/`:Cancel`).
* Supports `Connect`, `Once`, `BindToRenderStep`, `AttachToInstance`, `Extend` (nested troves), `Remove`, `Clean`, and `Destroy`.
* **Error-resilient LIFO teardown:** Cleans in reverse order so connections disconnect *before* instances destroy, and wraps each entry in `pcall` so one failing callback never blocks remaining cleanups or locks `IsCleaning`.

```luau
local trove = VibeCore.Trove.New()
trove:AttachToInstance(npcModel)

trove:Connect(npcModel.Humanoid.Died, function()
    print("Defeated!")
end)

trove:BindToRenderStep("NpcGlow", Enum.RenderPriority.Last.Value, function(dt)
    -- automatically unbound when npcModel is destroyed
end)
```

---

#### 2. `VibeCore.Streamable` — `StreamingEnabled` Done Right
Reactive observer built for `Workspace.StreamingEnabled = true`.
* **`Streamable.Observe(parent, childName, onPresent, requirePrimaryPart?)`**: Fires when the child streams in (optionally waiting for `Model.PrimaryPart`), hands you an isolated `ItemTrove` that auto-cleans on stream-out, and cleans itself up if `parent` is destroyed.
* **`Streamable.ObserveAll(parent, childNames, onAllPresent, requirePrimaryPart?)`**: Deduplicates names automatically and runs only when **all** siblings are present — immediately cleaning the group `Trove` if any single one streams out.

```luau
VibeCore.Streamable.Observe(workspace, "ShopNPC", function(npc, itemTrove)
    local prompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        itemTrove:Connect(prompt.Triggered, function(player)
            print(player.Name, "opened the shop!")
        end)
    end
end, true)
```

---

#### 3. `VibeCore.Signal` — Pure-Luau Signal (Zero `BindableEvent`)
Coroutine-recycling signal written in pure Luau — **no `Instance.new("BindableEvent")`, no deep-copied tables, preserves metatables and object references**.
* Works both as standalone instances (`Signal.New()`) and as a named global event bus (`Signal.Connect`, `Signal.Once`, `Signal.Wait`, `Signal.Fire`, `Signal.Destroy`).

```luau
local onHit = VibeCore.Signal.New()
onHit:Once(function(target)
    print("First hit:", target) -- auto-disconnects after firing once
end)
onHit:Fire(enemyObject)
```

---

#### 4. `VibeCore.TableUtil` — Pure Table Helpers
* `DeepCopy` (with `Seen` table for cyclic reference safety), `ShallowCopy`, `DeepEquals` (with `IgnoredKeys`), recursive `Reconcile`, `Filter`, `Map`, `Keys`, `Values`, and `Shuffle` (Fisher-Yates using an isolated `Random.new()` so global `math.random` is untouched).

```luau
local copy = VibeCore.TableUtil.DeepCopy(myTable)
VibeCore.TableUtil.Reconcile(playerData, DefaultTemplate)
local deck = VibeCore.TableUtil.Shuffle({ "A", "B", "C", "D" })
```

---

#### 5. `VibeCore.Codec` — `buffer` Binary Cursor + `Zstd` Compression
Built for **both** high-data simulators/tycoons and fast action/war games:
* **`Pack(table)` / `Unpack(raw, maxBytes?)`**: Automatically compresses JSON-compatible tables (nested or flat) with `EncodingService` (`Enum.CompressionAlgorithm.Zstd`) when they exceed `512` bytes, while letting tiny updates pass raw with zero overhead. **Includes built-in Zstd zip-bomb protection** via `GetDecompressedBufferSize` (default `2 MiB` cap) so exploiters can't crash your server.
* **`EncodeBase64(table)` / `DecodeBase64(str, maxBytes?)`**: Compresses huge plots, grids, or builds into Base64 strings for DataStores.
* **`NewWriter()` / `NewReader(buf)`**: Auto-growing binary cursor (`WriteU8/I8/U16/I16/U32/I32/F32/F64`, `WriteBool`, UTF-8 byte-safe `WriteString`, `WriteVector3`, `WriteColor3`, `WriteCFrame`) — zero manual byte-offset math.

```luau
-- 1) Simulator / Tycoon / Inventory sync:
remoteEvent:FireClient(player, VibeCore.Codec.Pack(largeInventory))
-- Receiver:
local inventory = VibeCore.Codec.Unpack(raw)

-- 2) War / FPS / Combat binary packet (zero manual byte offsets):
local w = VibeCore.Codec.NewWriter()
w:WriteU8(1):WriteVector3(hitPos):WriteU16(damage):WriteColor3(color):WriteString("Headshot")
remoteEvent:FireAllClients(w:Finish())
```

---

#### 6. `VibeCore.Rng` — Isolated `Random.new()` + Weighted Drops
Never share global `math.random()` state or naive `os.time()` seeds in economy, eggs, or lootboxes.
* **`Rng.New(seed?)`**: Creates an isolated `Random.new()` instance (OS-seeded 64-bit entropy by default, or deterministic seed when passed).
* **`Int(min, max)`**, **`Float(min?, max?)`**, **`Chance(percent)`** (supports decimals like `0.25%`), **`Pick(list)`**, and **`Weighted(entries, weightKey?)`** (supports both `{ { Name = "Dragon", Weight = 2 } }` arrays and `{ Common = 70, Secret = 0.5 }` dictionaries — weights don't have to sum to 100).

```luau
local eggRng = VibeCore.Rng.New()
local rarity = eggRng:Weighted({ Common = 70, Rare = 25, Mythic = 4.5, Secret = 0.5 })
if eggRng:Chance(1.5) then
    print("1.5% Shiny variant!")
end
```

---

### Real Studio Benchmarks (`Zstd`, Level 1)

Measured in Roblox Studio with **randomized, diverse** items (no identical clones):

| Payload | Raw JSON | `VibeCore.Codec` (`Zstd`) | Saved |
| :--- | :---: | :---: | :---: |
| **Diverse 200-Pet Inventory** | `32,706 B` | **`5,508 B`** | **-83.2%** |
| **300-Crop Garden Plot** (*Grow a Garden* style) | `24,199 B` | **`3,720 B`** | **-84.6%** |
| **Flat 250-Key Index Map** | `5,143 B` | **`578 B`** | **-88.8%** |
| **Binary Combat Packet** (`U8`+`I16`+`U32`+`F32`+`Bool`+UTF-8 String+`Vector3`+`Color3`+`CFrame`) | — | **`63 B` total** | — |

---

### Honest Caveats (What this does and does NOT do)

* **Base Ping:** No `buffer` or compression lowers your physical distance to a Roblox server. What `Codec` actually prevents are **bandwidth congestion and ping spikes** (especially on mobile/4G) when sending large or frequent payloads.
* **DataStore Compression:** Roblox allows **4 MB per DataStore key**. If your player save is ~20 KB (< 1% of the limit), keep it uncompressed so you can easily inspect/edit it in DataStore tools. Reach for `EncodeBase64` when saving **large builds, plots, grids, or huge inventories**.

---

### Credits & Inspiration
Inspired by proven Roblox engineering patterns from **Sleitnick's RbxUtil** (`Trove`, `Streamable`, `TableUtil`), **GoodSignal** (coroutine-recycling signals), and **@stewiepfing** ([YouTube Channel](https://www.youtube.com/@stewiepfing) — [Buffers & Serialization](https://www.youtube.com/watch?v=_2R2kzyw0bE) and [Your Roblox RNG Is Probably Predictable](https://www.youtube.com/watch?v=SyIpX2L-Hnk)) — rewritten from scratch into a single, zero-dependency package.

* **X / Twitter:** https://x.com/kalidriosDev
* **License:** MIT — free for any commercial or non-commercial Roblox game.

Feedback, edge cases, and suggestions are always welcome!
