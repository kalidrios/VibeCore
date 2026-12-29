--!strict
--[[
	VibeCore.TableUtil
	Pure table manipulation helpers to eliminate duplicated deepClone / deepCopyTable snippets.
	Includes cycle-safe DeepCopy, ShallowCopy, DeepEquals (with IgnoredKeys), recursive Reconcile,
	Filter, Map, Shuffle (Fisher-Yates with isolated Random.new()), Keys, and Values.
]]

local ShuffleRng = Random.new()

local TableUtil = {}

local function DeepCopyInternal(Source: any, Seen: { [any]: any }): any
	if type(Source) ~= "table" then
		return Source
	end
	if Seen[Source] ~= nil then
		return Seen[Source]
	end

	local Copy: { [any]: any } = {}
	Seen[Source] = Copy
	for Key, Value in pairs(Source) do
		Copy[DeepCopyInternal(Key, Seen)] = DeepCopyInternal(Value, Seen)
	end
	return Copy
end

function TableUtil.DeepCopy<T>(Source: T): T
	return DeepCopyInternal(Source, {})
end

function TableUtil.ShallowCopy<T>(Source: T): T
	if type(Source) ~= "table" then
		return Source
	end
	return table.clone(Source :: any) :: any
end

function TableUtil.DeepEquals(TableA: any, TableB: any, IgnoredKeys: { [any]: boolean }?): boolean
	if TableA == TableB then
		return true
	end
	if type(TableA) ~= "table" or type(TableB) ~= "table" then
		return false
	end

	for Key, Value in pairs(TableA) do
		if not (IgnoredKeys and IgnoredKeys[Key]) then
			if not TableUtil.DeepEquals(Value, TableB[Key], IgnoredKeys) then
				return false
			end
		end
	end

	for Key in pairs(TableB) do
		if not (IgnoredKeys and IgnoredKeys[Key]) and TableA[Key] == nil then
			return false
		end
	end

	return true
end

function TableUtil.Reconcile(Target: { [any]: any }, Template: { [any]: any }): { [any]: any }
	for Key, DefaultValue in pairs(Template) do
		if Target[Key] == nil then
			Target[Key] = TableUtil.DeepCopy(DefaultValue)
		elseif type(Target[Key]) == "table" and type(DefaultValue) == "table" then
			TableUtil.Reconcile(Target[Key], DefaultValue)
		end
	end
	return Target
end

function TableUtil.Filter<T>(List: { T }, Predicate: (T, number) -> boolean): { T }
	local Result: { T } = {}
	for Index, Value in ipairs(List) do
		if Predicate(Value, Index) then
			table.insert(Result, Value)
		end
	end
	return Result
end

function TableUtil.Map<T, U>(List: { T }, Mapper: (T, number) -> U): { U }
	local Result: { U } = table.create(#List)
	for Index, Value in ipairs(List) do
		Result[Index] = Mapper(Value, Index)
	end
	return Result
end

function TableUtil.Shuffle<T>(List: { T }, CustomRng: Random?): { T }
	local ActiveRng = CustomRng or ShuffleRng
	local Shuffled = table.clone(List)
	for Index = #Shuffled, 2, -1 do
		local SwapIndex = ActiveRng:NextInteger(1, Index)
		Shuffled[Index], Shuffled[SwapIndex] = Shuffled[SwapIndex], Shuffled[Index]
	end
	return Shuffled
end

function TableUtil.Keys<K, V>(Dictionary: { [K]: V }): { K }
	local Result: { K } = {}
	for Key in pairs(Dictionary) do
		table.insert(Result, Key)
	end
	return Result
end

function TableUtil.Values<K, V>(Dictionary: { [K]: V }): { V }
	local Result: { V } = {}
	for _, Value in pairs(Dictionary) do
		table.insert(Result, Value)
	end
	return Result
end

return TableUtil
