# VibeCore

**Zero-dependency, plug-and-play utility framework for any Roblox game** — built to prevent the exact bugs AI coding tools rarely warn you about (memory leaks, `StreamingEnabled` stalls, `BindableEvent` deep-copy overhead, duplicated table helpers, and bloated network/DataStore payloads).

Created by **[@kalidriosDev](https://x.com/kalidriosDev)**.

---

## Included Modules

| Module | What it solves |
| :--- | :--- |
| **`VibeCore.Trove`** | Deterministic LIFO cleanup container (`RBXScriptConnection`, `TweenBase`, `Instance`, functions, threads, nested troves, `BindToRenderStep`, `AttachToInstance`, `Once`). Error-resilient so one failing callback never blocks remaining cleanups. |
| **`VibeCore.Streamable`** | `StreamingEnabled`-safe reactive observer (`Observe` and `ObserveAll` with automatic name deduplication, optional `RequirePrimaryPart`, and automatic cleanup if the parent is destroyed). |
| **`VibeCore.TableUtil`** | Pure table helpers (`DeepCopy` with cycle protection, `ShallowCopy`, `DeepEquals` with `IgnoredKeys`, recursive `Reconcile`, `Filter`, `Map`, `Shuffle` with isolated `Random.new()`, `Keys`, `Values`). |
| **`VibeCore.Signal`** | Pure-Luau signal with coroutine recycling (zero `BindableEvent` instances, zero table deep-copy, preserves metatables & references). Supports both standalone `Signal.New()` and a named global bus (`Connect`, `Once`, `Wait`, `Fire`, `Destroy`). |
| **`VibeCore.Codec`** | Two-mode binary & compression toolkit: (1) `Pack`/`Unpack` + `EncodeBase64`/`DecodeBase64` (`Zstd` via `EncodingService` with built-in **zip-bomb protection** via `GetDecompressedBufferSize`), and (2) auto-growing binary cursor `NewWriter()`/`NewReader()` (`U8/I16/U32/F32/Bool/UTF-8 String/Vector3/Color3/CFrame`). |
| **`VibeCore.Rng`** | Isolated OS-seeded `Random.new()` wrapper (`Rng.New()`, `Int`, `Float`, `Chance`, `Pick`, `Weighted` for arrays or dictionaries) so economy/gacha/drop systems never share global `math.random()` state. |

---

## Realistic Studio Benchmarks (`VibeCore.Codec`, Zstd Level 1)

Measured in Roblox Studio with **randomized, diverse** items (no identical clones):

| Payload | Raw JSON | `VibeCore.Codec` (`Zstd`) | Saved |
| :--- | :---: | :---: | :---: |
| Diverse 200-Pet Inventory | `32,706 B` | `5,508 B` | **-83.2%** |
| 300-Crop Garden Plot (*Grow a Garden* style) | `24,199 B` | `3,720 B` | **-84.6%** |
| Flat 250-Key Index Dictionary | `5,143 B` | `578 B` | **-88.8%** |
| Binary Combat Packet (`U8` + `I16` + `U32` + `F32` + `Bool` + UTF-8 String + `Vector3` + `Color3` + `CFrame`) | — | **`63 B` total** | — |

---

## Installation

1. Drop the **`VibeCore`** `ModuleScript` (with `Trove`, `Streamable`, `TableUtil`, `Signal`, and `Codec` inside) into `ReplicatedStorage`.
2. Require it anywhere on Server or Client:
   ```luau
   local VibeCore = require(game.ReplicatedStorage.VibeCore)
   ```

---

## Quick Examples

### 1. `Trove` (Zero Memory Leaks)
```luau
local VibeCore = require(game.ReplicatedStorage.VibeCore)

local trove = VibeCore.Trove.New()
trove:AttachToInstance(npcModel)

trove:Connect(npcModel.Humanoid.Died, function()
	print("NPC defeated")
end)

trove:BindToRenderStep("NpcGlow", Enum.RenderPriority.Last.Value, function(dt)
	-- automatically unbound when npcModel is destroyed
end)
```

### 2. `Streamable` (`StreamingEnabled`-Safe)
```luau
local VibeCore = require(game.ReplicatedStorage.VibeCore)

VibeCore.Streamable.Observe(workspace, "ShopNPC", function(npc, itemTrove)
	local prompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		itemTrove:Connect(prompt.Triggered, function(player)
			print(player.Name, "opened the shop!")
		end)
	end
end, true) -- waits for Model.PrimaryPart too
```

### 3. `Codec` — Simulators / Tycoons / DataStores (`Zstd` + Zip-Bomb Guard)
```luau
local VibeCore = require(game.ReplicatedStorage.VibeCore)

-- Server -> Client (compresses when >= 512 bytes; tiny packets stay raw)
remoteEvent:FireClient(player, VibeCore.Codec.Pack(largeInventory))

-- Receiver (guards against Zstd zip-bombs via MaxDecompressedBytes)
remoteEvent.OnClientEvent:Connect(function(raw)
	local data = VibeCore.Codec.Unpack(raw)
end)

-- Optional: DataStore string compression for huge plots/grids
local savedString = VibeCore.Codec.EncodeBase64(gardenPlot)
local restoredPlot = VibeCore.Codec.DecodeBase64(savedString)
```

### 4. `Codec` — FPS / Combat / Action Games (Binary Cursor)
```luau
local VibeCore = require(game.ReplicatedStorage.VibeCore)

-- Sender (zero manual byte-offset math!)
local w = VibeCore.Codec.NewWriter()
w:WriteU8(1):WriteVector3(hitPos):WriteU16(damage):WriteColor3(tracerColor):WriteString("Headshot")
remoteEvent:FireAllClients(w:Finish())

-- Receiver
remoteEvent.OnClientEvent:Connect(function(buf)
	local r = VibeCore.Codec.NewReader(buf)
	local action = r:ReadU8()
	local pos = r:ReadVector3()
	local dmg = r:ReadU16()
	local color = r:ReadColor3()
	local tag = r:ReadString()
end)
```

### 5. `Signal` (Pure Luau — Zero `BindableEvent` Deep-Copy)
```luau
local VibeCore = require(game.ReplicatedStorage.VibeCore)

-- Standalone instance (preserves metatables & object references)
local onHit = VibeCore.Signal.New()
onHit:Once(function(hitData)
	print("First hit:", hitData)
end)
onHit:Fire(hitObject)

-- Or named global bus
VibeCore.Signal.Once("RoundStarted", function(mapName)
	print("Map:", mapName)
end)
VibeCore.Signal.Fire("RoundStarted", "Desert")
```

### 6. `TableUtil`
```luau
local VibeCore = require(game.ReplicatedStorage.VibeCore)

local copy = VibeCore.TableUtil.DeepCopy(myTable) -- cycle-safe
VibeCore.TableUtil.Reconcile(playerData, DefaultTemplate)
local shuffled = VibeCore.TableUtil.Shuffle({ "A", "B", "C", "D" })
```

### 7. `Rng` (Isolated `Random.new()` + Weighted Drops)
```luau
local VibeCore = require(game.ReplicatedStorage.VibeCore)

local eggRng = VibeCore.Rng.New() -- isolated from global math.random()
if eggRng:Chance(1.5) then
	print("1.5% Shiny roll!")
end

local rarity = eggRng:Weighted({ Common = 70, Rare = 25, Mythic = 4.5, Secret = 0.5 })
local drop = eggRng:Weighted({
	{ Name = "Cat", Weight = 60 },
	{ Name = "Dragon", Weight = 2 },
})
```

---

## Credits & Inspiration
Inspired by proven Roblox engineering patterns from **Sleitnick's RbxUtil** (`Trove`, `Streamable`, `TableUtil`), **GoodSignal** (coroutine-recycling pure-Luau signals), and **[@stewiepfing](https://www.youtube.com/@stewiepfing)**'s videos on Roblox `buffer` / `EncodingService` ([Buffers & Serialization](https://www.youtube.com/watch?v=_2R2kzyw0bE)) and RNG security ([Your Roblox RNG Is Probably Predictable](https://www.youtube.com/watch?v=SyIpX2L-Hnk)) — rewritten from scratch into a single, cohesive, zero-dependency Luau package.

## License
MIT — free to use, modify, and ship in any commercial or non-commercial Roblox experience.
