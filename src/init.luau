--!strict
--[[
	VibeCore - Lightweight, Zero-Dependency Utility Framework for Any Roblox Game
	Author: @kalidriosDev (https://x.com/kalidriosDev)

	Drop this ModuleScript into ReplicatedStorage and require it from anywhere
	(Server or Client):

		local VibeCore = require(game.ReplicatedStorage.VibeCore)

	Modules included:
		- VibeCore.Trove       Deterministic LIFO cleanup container (zero memory leaks)
		- VibeCore.Streamable  StreamingEnabled-safe reactive instance observer
		- VibeCore.TableUtil   Pure table manipulation helpers (cycle-safe DeepCopy, Reconcile, etc.)
		- VibeCore.Signal      Pure-Luau signal with coroutine recycling (zero BindableEvent)
		- VibeCore.Codec       buffer binary cursor + Zstandard compression (RemoteEvent & DataStore)
		- VibeCore.Rng         Isolated OS-seeded Random.new() + Weighted/Chance/Pick helpers
]]

local VibeCore = {
	Version = "1.0.0",
	Trove = require(script:WaitForChild("Trove")),
	Streamable = require(script:WaitForChild("Streamable")),
	TableUtil = require(script:WaitForChild("TableUtil")),
	Signal = require(script:WaitForChild("Signal")),
	Codec = require(script:WaitForChild("Codec")),
	Rng = require(script:WaitForChild("Rng")),
}

return table.freeze(VibeCore)
