--!strict
--[[
	VibeCore.Signal
	Pure-Luau signal with coroutine recycling (zero BindableEvent instances, zero table deep-copy,
	preserves metatables and object references).

	Supports BOTH:
		1. Standalone instances:
			local onDamaged = VibeCore.Signal.New()
			local conn = onDamaged:Connect(function(amount) ... end)
			onDamaged:Once(function(amount) ... end)
			onDamaged:Fire(25)
			onDamaged:Destroy()

		2. Global named event bus:
			VibeCore.Signal.Once("RoundStarted", function(mapName) ... end)
			VibeCore.Signal.Fire("RoundStarted", "Desert")
]]

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
	Destroy: (self: Connection) -> (),
}

export type SignalInstance = {
	Connect: (self: SignalInstance, Callback: (...any) -> ()) -> Connection,
	Once: (self: SignalInstance, Callback: (...any) -> ()) -> Connection,
	Wait: (self: SignalInstance) -> ...any,
	Fire: (self: SignalInstance, ...any) -> (),
	DisconnectAll: (self: SignalInstance) -> (),
	Destroy: (self: SignalInstance) -> (),
}

local FreeRunnerThread: thread? = nil

local function AcquireRunnerThreadAndCallEventHandler(Fn: (...any) -> (), ...: any)
	local AcquiredRunnerThread = FreeRunnerThread
	FreeRunnerThread = nil
	Fn(...)
	FreeRunnerThread = AcquiredRunnerThread
end

local function RunEventHandlerInFreeThread(...: any)
	AcquireRunnerThreadAndCallEventHandler(...)
	while true do
		AcquireRunnerThreadAndCallEventHandler(coroutine.yield())
	end
end

local ConnectionClass = {}
ConnectionClass.__index = ConnectionClass

function ConnectionClass.Disconnect(self: any)
	if not self.Connected then
		return
	end
	self.Connected = false

	local SignalObj = self._Signal
	if SignalObj._Head == self then
		SignalObj._Head = self._Next
	else
		local Prev = SignalObj._Head
		while Prev and Prev._Next ~= self do
			Prev = Prev._Next
		end
		if Prev then
			Prev._Next = self._Next
		end
	end
end

ConnectionClass.Destroy = ConnectionClass.Disconnect

local SignalClass = {}
SignalClass.__index = SignalClass

function SignalClass.New(): SignalInstance
	local Obj: any = setmetatable({
		_Head = nil,
	}, SignalClass)
	return Obj :: SignalInstance
end

function SignalClass.Connect(self: any, Callback: (...any) -> ()): Connection
	local Conn: any = setmetatable({
		Connected = true,
		_Signal = self,
		_Fn = Callback,
		_Next = self._Head,
	}, ConnectionClass)
	self._Head = Conn
	return Conn :: Connection
end

function SignalClass.Once(self: any, Callback: (...any) -> ()): Connection
	local Conn: Connection
	Conn = self:Connect(function(...: any)
		if Conn.Connected then
			Conn:Disconnect()
		end
		Callback(...)
	end)
	return Conn
end

function SignalClass.Wait(self: any): ...any
	local WaitingCoroutine = coroutine.running()
	local Conn: Connection
	Conn = self:Connect(function(...: any)
		Conn:Disconnect()
		task.spawn(WaitingCoroutine, ...)
	end)
	return coroutine.yield()
end

function SignalClass.Fire(self: any, ...: any)
	local Item = self._Head
	while Item do
		if Item.Connected then
			if not FreeRunnerThread then
				FreeRunnerThread = coroutine.create(RunEventHandlerInFreeThread)
			end
			task.spawn(FreeRunnerThread :: thread, Item._Fn, ...)
		end
		Item = Item._Next
	end
end

function SignalClass.DisconnectAll(self: any)
	local Item = self._Head
	while Item do
		Item.Connected = false
		Item = Item._Next
	end
	self._Head = nil
end

SignalClass.Destroy = SignalClass.DisconnectAll

-- Named global event bus built on top of SignalClass
local NamedSignals: { [string]: SignalInstance } = {}

local function GetOrCreateNamed(EventName: string): SignalInstance
	local Existing = NamedSignals[EventName]
	if not Existing then
		Existing = SignalClass.New()
		NamedSignals[EventName] = Existing
	end
	return Existing
end

local Signal = {}

function Signal.New(): SignalInstance
	return SignalClass.New()
end

function Signal.Connect(EventName: string, Callback: (...any) -> ()): Connection
	return GetOrCreateNamed(EventName):Connect(Callback)
end

function Signal.Once(EventName: string, Callback: (...any) -> ()): Connection
	return GetOrCreateNamed(EventName):Once(Callback)
end

function Signal.Wait(EventName: string): ...any
	return GetOrCreateNamed(EventName):Wait()
end

function Signal.Fire(EventName: string, ...: any)
	local Existing = NamedSignals[EventName]
	if Existing then
		Existing:Fire(...)
	end
end

function Signal.Destroy(EventName: string)
	local Existing = NamedSignals[EventName]
	if Existing then
		NamedSignals[EventName] = nil
		Existing:Destroy()
	end
end

return Signal
