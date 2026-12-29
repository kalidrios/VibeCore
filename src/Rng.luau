--!strict
--[[
	VibeCore.Rng
	Isolated Random.new() wrapper (OS-seeded 64-bit entropy) designed to replace global math.random()
	in economy, gacha, lootbox, egg hatching, and drop systems.

	Supports BOTH:
		1. Isolated per-system generators (recommended for economy/drops):
			local eggRng = VibeCore.Rng.New()
			local drop = eggRng:Weighted(eggDrops)

		2. Module-level convenience helpers (isolated from math.random):
			VibeCore.Rng.Chance(2.5) -- 2.5% chance
			VibeCore.Rng.Pick({ "Sword", "Bow", "Staff" })
			VibeCore.Rng.Weighted({ Common = 70, Rare = 25, Secret = 5 })
]]

export type RngInstance = {
	Int: (self: RngInstance, Min: number, Max: number) -> number,
	Float: (self: RngInstance, Min: number?, Max: number?) -> number,
	Chance: (self: RngInstance, Percent: number) -> boolean,
	Pick: <T>(self: RngInstance, List: { T }) -> T?,
	Weighted: (self: RngInstance, Entries: { [any]: any }, WeightKey: string?) -> any,
	NextUnitVector: (self: RngInstance) -> Vector3,
	Clone: (self: RngInstance) -> RngInstance,
}

local RngClass = {}
RngClass.__index = RngClass

function RngClass.New(Seed: number?): RngInstance
	local Inner = if type(Seed) == "number" then Random.new(Seed) else Random.new()
	local Obj: any = setmetatable({
		_Random = Inner,
	}, RngClass)
	return Obj :: RngInstance
end

function RngClass.Int(self: any, Min: number, Max: number): number
	return self._Random:NextInteger(Min, Max)
end

function RngClass.Float(self: any, Min: number?, Max: number?): number
	if Min ~= nil and Max ~= nil then
		return self._Random:NextNumber(Min, Max)
	end
	return self._Random:NextNumber()
end

-- Returns true with `Percent` probability (0..100). Supports decimals like 0.25 (0.25%).
function RngClass.Chance(self: any, Percent: number): boolean
	if Percent <= 0 then
		return false
	end
	if Percent >= 100 then
		return true
	end
	return self._Random:NextNumber(0, 100) < Percent
end

function RngClass.Pick<T>(self: any, List: { T }): T?
	local Count = #List
	if Count == 0 then
		return nil
	end
	return List[self._Random:NextInteger(1, Count)]
end

--[[
	Weighted random selection supporting both:
		- Array of tables: { { Name = "Cat", Weight = 70 }, { Name = "Dragon", Weight = 5 } }
		  (pass WeightKey to use a custom field name instead of "Weight")
		- Dictionary of weights: { Common = 70, Rare = 25, Secret = 5 } -> returns winning key
	Weights do NOT need to sum to 100; any positive numbers work.
]]
function RngClass.Weighted(self: any, Entries: { [any]: any }, WeightKey: string?): any
	local KeyName = WeightKey or "Weight"

	-- Array-of-entries mode
	if #Entries > 0 then
		local TotalWeight = 0
		for _, Entry in ipairs(Entries) do
			local W = if type(Entry) == "table" then tonumber(Entry[KeyName]) else nil
			if W and W > 0 then
				TotalWeight += W
			end
		end
		if TotalWeight <= 0 then
			return nil
		end

		local Roll = self._Random:NextNumber(0, TotalWeight)
		local Accum = 0
		local LastValid: any = nil
		for _, Entry in ipairs(Entries) do
			local W = if type(Entry) == "table" then tonumber(Entry[KeyName]) else nil
			if W and W > 0 then
				LastValid = Entry
				Accum += W
				if Roll <= Accum then
					return Entry
				end
			end
		end
		return LastValid
	end

	-- Dictionary { [ItemKey] = Weight } mode
	local Keys: { any } = {}
	local TotalWeight = 0
	for Key, Weight in pairs(Entries) do
		if type(Weight) == "number" and Weight > 0 then
			table.insert(Keys, Key)
			TotalWeight += Weight
		end
	end
	if TotalWeight <= 0 then
		return nil
	end

	local Roll = self._Random:NextNumber(0, TotalWeight)
	local Accum = 0
	local LastKey: any = nil
	for _, Key in ipairs(Keys) do
		local Weight = Entries[Key]
		LastKey = Key
		Accum += Weight
		if Roll <= Accum then
			return Key
		end
	end
	return LastKey
end

function RngClass.NextUnitVector(self: any): Vector3
	return self._Random:NextUnitVector()
end

function RngClass.Clone(self: any): RngInstance
	local Obj: any = setmetatable({
		_Random = self._Random:Clone(),
	}, RngClass)
	return Obj :: RngInstance
end

-- Default shared instance (isolated from global math.random)
local DefaultRng = RngClass.New()

local Rng = {}

function Rng.New(Seed: number?): RngInstance
	return RngClass.New(Seed)
end

function Rng.Int(Min: number, Max: number): number
	return DefaultRng:Int(Min, Max)
end

function Rng.Float(Min: number?, Max: number?): number
	return DefaultRng:Float(Min, Max)
end

function Rng.Chance(Percent: number): boolean
	return DefaultRng:Chance(Percent)
end

function Rng.Pick<T>(List: { T }): T?
	return DefaultRng:Pick(List)
end

function Rng.Weighted(Entries: { [any]: any }, WeightKey: string?): any
	return DefaultRng:Weighted(Entries, WeightKey)
end

function Rng.NextUnitVector(): Vector3
	return DefaultRng:NextUnitVector()
end

return Rng
