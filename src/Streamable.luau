--!strict
--[[
	VibeCore.Streamable
	Reactive observer compatible with Workspace.StreamingEnabled = true.
	Eliminates blocking WaitForChild yields and dangling references on stream-out.
]]

local Trove = require(script.Parent:WaitForChild("Trove"))

export type TroveType = Trove.Trove

local Streamable = {}

--[[
	Observes a direct child of ParentInstance by ChildName across StreamingEnabled cycles.
	Runs OnPresent(ChildInstance, ItemTrove) whenever the child streams in (optionally waiting
	for Model.PrimaryPart when RequirePrimaryPart is true).
	Cleans ItemTrove automatically when the child streams out or is removed, and cleans RootTrove
	automatically if ParentInstance itself is destroyed.
]]
function Streamable.Observe(
	ParentInstance: Instance,
	ChildName: string,
	OnPresent: (Instance, TroveType) -> (),
	RequirePrimaryPart: boolean?
): TroveType
	local RootTrove = Trove.New()
	local ActiveChild: Instance? = nil
	local ActiveItemTrove: TroveType? = nil
	local PrimaryPartConnection: RBXScriptConnection? = nil

	local function ClearPrimaryPartWait()
		if PrimaryPartConnection then
			PrimaryPartConnection:Disconnect()
			PrimaryPartConnection = nil
		end
	end

	local function DeactivateCurrent()
		ClearPrimaryPartWait()
		if ActiveItemTrove then
			local PreviousTrove = ActiveItemTrove
			ActiveItemTrove = nil
			PreviousTrove:Clean()
		end
		ActiveChild = nil
	end

	local function ActivateChild(TargetChild: Instance)
		if ActiveChild == TargetChild and ActiveItemTrove ~= nil then
			return
		end
		DeactivateCurrent()
		ActiveChild = TargetChild

		if RequirePrimaryPart == true and TargetChild:IsA("Model") and TargetChild.PrimaryPart == nil then
			PrimaryPartConnection = TargetChild:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
				if ActiveChild == TargetChild and TargetChild.PrimaryPart ~= nil then
					ClearPrimaryPartWait()
					local ItemTrove = Trove.New()
					ActiveItemTrove = ItemTrove
					OnPresent(TargetChild, ItemTrove)
				end
			end)
			return
		end

		local ItemTrove = Trove.New()
		ActiveItemTrove = ItemTrove
		OnPresent(TargetChild, ItemTrove)
	end

	RootTrove:Add(DeactivateCurrent)

	if ParentInstance:IsDescendantOf(game) then
		RootTrove:Connect(ParentInstance.Destroying, function()
			RootTrove:Destroy()
		end)
	end

	RootTrove:Connect(ParentInstance.ChildAdded, function(Child: Instance)
		if Child.Name == ChildName and ActiveChild == nil then
			ActivateChild(Child)
		end
	end)

	RootTrove:Connect(ParentInstance.ChildRemoved, function(Child: Instance)
		if Child == ActiveChild then
			DeactivateCurrent()
			local Replacement = ParentInstance:FindFirstChild(ChildName)
			if Replacement then
				ActivateChild(Replacement)
			end
		end
	end)

	local ExistingChild = ParentInstance:FindFirstChild(ChildName)
	if ExistingChild then
		ActivateChild(ExistingChild)
	end

	return RootTrove
end

--[[
	Observes a group of direct sibling children under ParentInstance simultaneously.
	Deduplicates ChildNames automatically, runs OnAllPresent(InstancesByName, GroupTrove)
	only when every unique child is present, and cleans GroupTrove if any single member streams out.
]]
function Streamable.ObserveAll(
	ParentInstance: Instance,
	ChildNames: { string },
	OnAllPresent: ({ [string]: Instance }, TroveType) -> (),
	RequirePrimaryPart: boolean?
): TroveType
	local RootTrove = Trove.New()
	local UniqueNames: { string } = {}
	local SeenNames: { [string]: boolean } = {}
	for _, Name in ipairs(ChildNames) do
		if not SeenNames[Name] then
			SeenNames[Name] = true
			table.insert(UniqueNames, Name)
		end
	end

	local PresentMap: { [string]: Instance } = {}
	local PresentCount = 0
	local ExpectedCount = #UniqueNames
	local GroupTrove: TroveType? = nil

	local function ClearGroup()
		if GroupTrove then
			local PreviousTrove = GroupTrove
			GroupTrove = nil
			PreviousTrove:Clean()
		end
	end

	RootTrove:Add(ClearGroup)

	if ExpectedCount == 0 then
		local EmptyTrove = Trove.New()
		GroupTrove = EmptyTrove
		OnAllPresent({}, EmptyTrove)
		return RootTrove
	end

	for _, ChildName in ipairs(UniqueNames) do
		local ChildWatcher = Streamable.Observe(ParentInstance, ChildName, function(ChildInstance: Instance, ItemTrove: TroveType)
			if PresentMap[ChildName] == nil then
				PresentCount += 1
			end
			PresentMap[ChildName] = ChildInstance

			ItemTrove:Add(function()
				if PresentMap[ChildName] == ChildInstance then
					PresentMap[ChildName] = nil
					PresentCount -= 1
					ClearGroup()
				end
			end)

			if PresentCount == ExpectedCount and GroupTrove == nil then
				local Snapshot: { [string]: Instance } = {}
				for Key, Value in pairs(PresentMap) do
					Snapshot[Key] = Value
				end
				local ActiveGroup = Trove.New()
				GroupTrove = ActiveGroup
				OnAllPresent(Snapshot, ActiveGroup)
			end
		end, RequirePrimaryPart)

		RootTrove:Add(ChildWatcher)
	end

	return RootTrove
end

return Streamable
