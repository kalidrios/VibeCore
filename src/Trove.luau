--!strict
--[[
	VibeCore.Trove
	Deterministic LIFO cleanup manager to prevent memory leaks in UIs, prompts, cutscenes, VFX, and tools.
	Automatically resolves teardown methods by type:
		- RBXScriptConnection -> :Disconnect()
		- TweenBase           -> :Cancel()
		- Instance            -> :Destroy()
		- function            -> ()
		- thread              -> task.cancel()
		- table               -> :Clean() / :Destroy() / :Disconnect() / :Cancel()
]]

local RunService = game:GetService("RunService")

local FunctionMarker = newproxy()
local ThreadMarker = newproxy()

type CleanupEntry = {
	Object: any,
	CleanupMethod: any,
}

export type Trove = {
	Add: <T>(self: Trove, Object: T, CleanupMethod: string?) -> T,
	Connect: (self: Trove, Signal: any, Callback: (...any) -> ()) -> any,
	Once: (self: Trove, Signal: any, Callback: (...any) -> ()) -> any,
	BindToRenderStep: (self: Trove, BindingName: string, Priority: number, Callback: (number) -> ()) -> (),
	AttachToInstance: (self: Trove, TargetInstance: Instance) -> RBXScriptConnection,
	Extend: (self: Trove) -> Trove,
	Remove: (self: Trove, Object: any) -> boolean,
	Clean: (self: Trove) -> (),
	Destroy: (self: Trove) -> (),
}

local TroveClass = {}
TroveClass.__index = TroveClass

local function ResolveCleanupMethod(Object: any, ExplicitMethod: string?): any
	if ExplicitMethod ~= nil then
		return ExplicitMethod
	end

	local ObjectType = typeof(Object)
	if ObjectType == "function" then
		return FunctionMarker
	elseif ObjectType == "thread" then
		return ThreadMarker
	elseif ObjectType == "RBXScriptConnection" then
		return "Disconnect"
	elseif ObjectType == "Instance" then
		if Object:IsA("TweenBase") then
			return "Cancel"
		end
		return "Destroy"
	elseif ObjectType == "table" then
		if type(Object.Clean) == "function" then
			return "Clean"
		elseif type(Object.Destroy) == "function" then
			return "Destroy"
		elseif type(Object.Disconnect) == "function" then
			return "Disconnect"
		elseif type(Object.Cancel) == "function" then
			return "Cancel"
		end
	end

	error(string.format("[VibeCore.Trove] Cannot determine cleanup method for object of type '%s'", ObjectType))
end

local function RunCleanupEntry(Entry: CleanupEntry)
	local Object = Entry.Object
	local CleanupMethod = Entry.CleanupMethod

	local Ok, Err = pcall(function()
		if CleanupMethod == FunctionMarker then
			Object()
		elseif CleanupMethod == ThreadMarker then
			if coroutine.status(Object) ~= "dead" and Object ~= coroutine.running() then
				task.cancel(Object)
			end
		else
			local Method = Object[CleanupMethod]
			if type(Method) == "function" then
				Method(Object)
			end
		end
	end)

	if not Ok then
		warn("[VibeCore.Trove] Cleanup callback error:", Err)
	end
end

function TroveClass.New(): Trove
	local InstanceData: any = setmetatable({
		Entries = {} :: { CleanupEntry },
		IsCleaning = false,
	}, TroveClass)
	return InstanceData :: Trove
end

function TroveClass.Add<T>(self: any, Object: T, CleanupMethod: string?): T
	if self.IsCleaning then
		error("[VibeCore.Trove] Cannot add objects while cleaning")
	end

	local ResolvedMethod = ResolveCleanupMethod(Object, CleanupMethod)
	table.insert(self.Entries, {
		Object = Object,
		CleanupMethod = ResolvedMethod,
	})
	return Object
end

function TroveClass.Connect(self: any, Signal: any, Callback: (...any) -> ()): any
	return self:Add(Signal:Connect(Callback))
end

function TroveClass.Once(self: any, Signal: any, Callback: (...any) -> ()): any
	return self:Add(Signal:Once(Callback))
end

function TroveClass.BindToRenderStep(self: any, BindingName: string, Priority: number, Callback: (number) -> ())
	RunService:BindToRenderStep(BindingName, Priority, Callback)
	self:Add(function()
		RunService:UnbindFromRenderStep(BindingName)
	end)
end

function TroveClass.AttachToInstance(self: any, TargetInstance: Instance): RBXScriptConnection
	if not TargetInstance:IsDescendantOf(game) then
		warn(string.format("[VibeCore.Trove] AttachToInstance called on '%s' outside DataModel", TargetInstance.Name))
	end
	return self:Connect(TargetInstance.Destroying, function()
		self:Destroy()
	end)
end

function TroveClass.Extend(self: any): Trove
	return self:Add(TroveClass.New())
end

-- Removes Object from the Trove and runs its cleanup immediately.
function TroveClass.Remove(self: any, Object: any): boolean
	if self.IsCleaning then
		return false
	end

	local Entries = self.Entries
	for Index = #Entries, 1, -1 do
		if Entries[Index].Object == Object then
			local Entry = table.remove(Entries, Index)
			if Entry then
				RunCleanupEntry(Entry)
			end
			return true
		end
	end
	return false
end

function TroveClass.Clean(self: any)
	if self.IsCleaning then
		return
	end
	self.IsCleaning = true

	local Entries = self.Entries
	-- Clean in reverse registration order (LIFO) so dependent connections disconnect before instances destroy.
	for Index = #Entries, 1, -1 do
		local Entry = Entries[Index]
		Entries[Index] = nil
		RunCleanupEntry(Entry)
	end

	self.IsCleaning = false
end

function TroveClass.Destroy(self: any)
	self:Clean()
end

return TroveClass
