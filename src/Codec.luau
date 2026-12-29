--!strict
--[[
	VibeCore.Codec
	Zero-dependency binary buffer cursor + Zstandard (EncodingService) compression toolkit.

	Two modes built for ANY Roblox genre:
	1. High-level table compression (simulators, tycoons, inventories, plots, DataStores):
		local packed = VibeCore.Codec.Pack(myLargeTable)
		remoteEvent:FireClient(player, packed)
		-- Receiver (includes Zstd zip-bomb protection via MaxDecompressedBytes):
		local data = VibeCore.Codec.Unpack(packed)

	2. Low-level binary packets with auto-growing cursor (FPS, combat, projectiles, state sync):
		local w = VibeCore.Codec.NewWriter()
		w:WriteU8(1):WriteVector3(hitPos):WriteU16(damage):WriteString("Headshot")
		remoteEvent:FireAllClients(w:Finish())

		local r = VibeCore.Codec.NewReader(buf)
		local action, pos, dmg, tag = r:ReadU8(), r:ReadVector3(), r:ReadU16(), r:ReadString()
]]

local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")

local Codec = {}

Codec.DefaultMinBytes = 512
Codec.DefaultCompressionLevel = 1
Codec.DefaultMaxDecompressedBytes = 2 * 1024 * 1024 -- 2 MiB zip-bomb guard

-- Fast O(4) heuristic: skip JSONEncode on tiny primitive packets like { Money = 500 }.
local function ShouldAttemptCompression(Payload: any): boolean
	if type(Payload) ~= "table" then
		return false
	end
	local KeyCount = 0
	for _, Value in pairs(Payload) do
		if type(Value) == "table" then
			return true
		end
		KeyCount += 1
		if KeyCount >= 4 then
			return true
		end
	end
	return false
end

local function SafeDecompress(Compressed: buffer, MaxBytes: number): (boolean, buffer | string)
	local SizeOk, ExpectedSize = pcall(function()
		return EncodingService:GetDecompressedBufferSize(Compressed, Enum.CompressionAlgorithm.Zstd)
	end)
	if not SizeOk or type(ExpectedSize) ~= "number" or ExpectedSize < 0 then
		return false, "Invalid Zstd header"
	end
	if ExpectedSize > MaxBytes then
		return false, string.format("Decompressed size (%d B) exceeds limit (%d B)", ExpectedSize, MaxBytes)
	end

	local Ok, Result = pcall(function()
		return EncodingService:DecompressBuffer(Compressed, Enum.CompressionAlgorithm.Zstd)
	end)
	if not Ok or typeof(Result) ~= "buffer" then
		return false, tostring(Result)
	end
	return true, Result
end

--[[
	Packs a JSON-compatible table into a Zstd-compressed buffer when its encoded size
	meets MinBytes and compression actually shrinks it. Otherwise returns Payload raw.
]]
function Codec.Pack(Payload: any, MinBytes: number?, CompressionLevel: number?): any
	if not ShouldAttemptCompression(Payload) then
		return Payload
	end

	local Threshold = MinBytes or Codec.DefaultMinBytes
	local Level = CompressionLevel or Codec.DefaultCompressionLevel

	local EncodeOk, JsonString = pcall(HttpService.JSONEncode, HttpService, Payload)
	if not EncodeOk or type(JsonString) ~= "string" or #JsonString < Threshold then
		return Payload
	end

	local RawBuffer = buffer.fromstring(JsonString)
	local CompressOk, Compressed = pcall(function()
		return EncodingService:CompressBuffer(RawBuffer, Enum.CompressionAlgorithm.Zstd, Level)
	end)

	if CompressOk and typeof(Compressed) == "buffer" and buffer.len(Compressed) < buffer.len(RawBuffer) then
		return Compressed
	end

	return Payload
end

--[[
	Unpacks a Zstd buffer produced by Codec.Pack back into a Luau table.
	Guards against decompression bombs using MaxDecompressedBytes (default 2 MiB).
]]
function Codec.Unpack(Raw: any, MaxDecompressedBytes: number?): any
	if typeof(Raw) ~= "buffer" then
		return Raw
	end

	local Limit = MaxDecompressedBytes or Codec.DefaultMaxDecompressedBytes
	local DecompOk, DecompressedOrErr = SafeDecompress(Raw, Limit)
	if not DecompOk then
		warn("[VibeCore.Codec] Rejected buffer payload:", DecompressedOrErr)
		return nil
	end

	local DecodeOk, Decoded = pcall(HttpService.JSONDecode, HttpService, buffer.tostring(DecompressedOrErr :: buffer))
	if DecodeOk then
		return Decoded
	end

	warn("[VibeCore.Codec] Failed to decode JSON payload:", Decoded)
	return nil
end

--[[
	Compresses a JSON-compatible table with Zstd and encodes it as Base64 for DataStore string keys.
]]
function Codec.EncodeBase64(Payload: any, CompressionLevel: number?): string?
	local Level = CompressionLevel or Codec.DefaultCompressionLevel
	local EncodeOk, JsonString = pcall(HttpService.JSONEncode, HttpService, Payload)
	if not EncodeOk or type(JsonString) ~= "string" then
		return nil
	end

	local RawBuffer = buffer.fromstring(JsonString)
	local CompressOk, Compressed = pcall(function()
		return EncodingService:CompressBuffer(RawBuffer, Enum.CompressionAlgorithm.Zstd, Level)
	end)
	if not CompressOk or typeof(Compressed) ~= "buffer" then
		return nil
	end

	local Base64Buffer = EncodingService:Base64Encode(Compressed)
	return buffer.tostring(Base64Buffer)
end

--[[
	Decodes a Base64 string produced by Codec.EncodeBase64 back into a Luau table.
]]
function Codec.DecodeBase64(EncodedString: string, MaxDecompressedBytes: number?): any
	if type(EncodedString) ~= "string" or #EncodedString == 0 then
		return nil
	end

	local B64Ok, Compressed = pcall(function()
		return EncodingService:Base64Decode(buffer.fromstring(EncodedString))
	end)
	if not B64Ok or typeof(Compressed) ~= "buffer" then
		warn("[VibeCore.Codec] Invalid Base64 payload:", Compressed)
		return nil
	end

	local Limit = MaxDecompressedBytes or Codec.DefaultMaxDecompressedBytes
	local DecompOk, DecompressedOrErr = SafeDecompress(Compressed, Limit)
	if not DecompOk then
		warn("[VibeCore.Codec] Rejected Base64 payload:", DecompressedOrErr)
		return nil
	end

	local DecodeOk, Decoded = pcall(HttpService.JSONDecode, HttpService, buffer.tostring(DecompressedOrErr :: buffer))
	if DecodeOk then
		return Decoded
	end

	warn("[VibeCore.Codec] Failed to decode Base64 JSON payload:", Decoded)
	return nil
end

--[[
	Measures raw JSON byte size vs Zstd compressed buffer size.
]]
function Codec.Measure(Payload: any, CompressionLevel: number?): { RawBytes: number, CompressedBytes: number, SavedPercent: number }
	local Level = CompressionLevel or Codec.DefaultCompressionLevel
	local JsonString = HttpService:JSONEncode(Payload)
	local RawBuffer = buffer.fromstring(JsonString)
	local Compressed = EncodingService:CompressBuffer(RawBuffer, Enum.CompressionAlgorithm.Zstd, Level)
	local RawBytes = buffer.len(RawBuffer)
	local CompressedBytes = buffer.len(Compressed)
	local SavedPercent = if RawBytes > 0 then (1 - CompressedBytes / RawBytes) * 100 else 0

	return {
		RawBytes = RawBytes,
		CompressedBytes = CompressedBytes,
		SavedPercent = SavedPercent,
	}
end

-- | Binary Cursor Writer & Reader (zero manual byte-offset math) | --

local WriterClass = {}
WriterClass.__index = WriterClass

local function EnsureCapacity(self: any, ExtraBytes: number)
	local Needed = self._Offset + ExtraBytes
	if Needed <= self._Capacity then
		return
	end
	local NewCapacity = math.max(self._Capacity * 2, Needed)
	local NewBuf = buffer.create(NewCapacity)
	buffer.copy(NewBuf, 0, self._Buffer, 0, self._Offset)
	self._Buffer = NewBuf
	self._Capacity = NewCapacity
end

function Codec.NewWriter(InitialBytes: number?)
	local Cap = math.max(16, math.floor(InitialBytes or 64))
	return setmetatable({
		_Buffer = buffer.create(Cap),
		_Capacity = Cap,
		_Offset = 0,
	}, WriterClass)
end

function WriterClass.WriteU8(self: any, Value: number)
	EnsureCapacity(self, 1)
	buffer.writeu8(self._Buffer, self._Offset, Value)
	self._Offset += 1
	return self
end

function WriterClass.WriteI8(self: any, Value: number)
	EnsureCapacity(self, 1)
	buffer.writei8(self._Buffer, self._Offset, Value)
	self._Offset += 1
	return self
end

function WriterClass.WriteU16(self: any, Value: number)
	EnsureCapacity(self, 2)
	buffer.writeu16(self._Buffer, self._Offset, Value)
	self._Offset += 2
	return self
end

function WriterClass.WriteI16(self: any, Value: number)
	EnsureCapacity(self, 2)
	buffer.writei16(self._Buffer, self._Offset, Value)
	self._Offset += 2
	return self
end

function WriterClass.WriteU32(self: any, Value: number)
	EnsureCapacity(self, 4)
	buffer.writeu32(self._Buffer, self._Offset, Value)
	self._Offset += 4
	return self
end

function WriterClass.WriteI32(self: any, Value: number)
	EnsureCapacity(self, 4)
	buffer.writei32(self._Buffer, self._Offset, Value)
	self._Offset += 4
	return self
end

function WriterClass.WriteF32(self: any, Value: number)
	EnsureCapacity(self, 4)
	buffer.writef32(self._Buffer, self._Offset, Value)
	self._Offset += 4
	return self
end

function WriterClass.WriteF64(self: any, Value: number)
	EnsureCapacity(self, 8)
	buffer.writef64(self._Buffer, self._Offset, Value)
	self._Offset += 8
	return self
end

function WriterClass.WriteBool(self: any, Value: boolean)
	return self:WriteU8(if Value then 1 else 0)
end

-- Length-prefixed UTF-8 byte-safe string (up to 65,535 bytes).
function WriterClass.WriteString(self: any, Value: string)
	local ByteLen = #Value
	assert(ByteLen <= 65535, "[VibeCore.Codec] WriteString exceeds 65,535 byte limit")
	EnsureCapacity(self, 2 + ByteLen)
	buffer.writeu16(self._Buffer, self._Offset, ByteLen)
	self._Offset += 2
	if ByteLen > 0 then
		buffer.writestring(self._Buffer, self._Offset, Value, ByteLen)
		self._Offset += ByteLen
	end
	return self
end

function WriterClass.WriteVector3(self: any, Value: Vector3)
	EnsureCapacity(self, 12)
	buffer.writef32(self._Buffer, self._Offset, Value.X)
	buffer.writef32(self._Buffer, self._Offset + 4, Value.Y)
	buffer.writef32(self._Buffer, self._Offset + 8, Value.Z)
	self._Offset += 12
	return self
end

function WriterClass.WriteColor3(self: any, Value: Color3)
	EnsureCapacity(self, 3)
	buffer.writeu8(self._Buffer, self._Offset, math.clamp(math.round(Value.R * 255), 0, 255))
	buffer.writeu8(self._Buffer, self._Offset + 1, math.clamp(math.round(Value.G * 255), 0, 255))
	buffer.writeu8(self._Buffer, self._Offset + 2, math.clamp(math.round(Value.B * 255), 0, 255))
	self._Offset += 3
	return self
end

-- Compact 24-byte CFrame (position f32x3 + axis-angle vector f32x3).
function WriterClass.WriteCFrame(self: any, Value: CFrame)
	local Axis, Angle = Value:ToAxisAngle()
	self:WriteVector3(Value.Position)
	self:WriteVector3(Axis * Angle)
	return self
end

function WriterClass.Finish(self: any): buffer
	local FinalBuf = buffer.create(self._Offset)
	if self._Offset > 0 then
		buffer.copy(FinalBuf, 0, self._Buffer, 0, self._Offset)
	end
	return FinalBuf
end

function WriterClass.FinishCompressed(self: any, CompressionLevel: number?): buffer
	local FinalBuf = self:Finish()
	return EncodingService:CompressBuffer(FinalBuf, Enum.CompressionAlgorithm.Zstd, CompressionLevel or Codec.DefaultCompressionLevel)
end

local ReaderClass = {}
ReaderClass.__index = ReaderClass

function Codec.NewReader(SourceBuffer: buffer)
	return setmetatable({
		_Buffer = SourceBuffer,
		_Length = buffer.len(SourceBuffer),
		_Offset = 0,
	}, ReaderClass)
end

function Codec.NewReaderCompressed(CompressedBuffer: buffer, MaxDecompressedBytes: number?)
	local Ok, DecompressedOrErr = SafeDecompress(CompressedBuffer, MaxDecompressedBytes or Codec.DefaultMaxDecompressedBytes)
	if not Ok then
		error("[VibeCore.Codec] " .. tostring(DecompressedOrErr))
	end
	return Codec.NewReader(DecompressedOrErr :: buffer)
end

function ReaderClass.RemainingBytes(self: any): number
	return math.max(0, self._Length - self._Offset)
end

function ReaderClass.ReadU8(self: any): number
	local V = buffer.readu8(self._Buffer, self._Offset)
	self._Offset += 1
	return V
end

function ReaderClass.ReadI8(self: any): number
	local V = buffer.readi8(self._Buffer, self._Offset)
	self._Offset += 1
	return V
end

function ReaderClass.ReadU16(self: any): number
	local V = buffer.readu16(self._Buffer, self._Offset)
	self._Offset += 2
	return V
end

function ReaderClass.ReadI16(self: any): number
	local V = buffer.readi16(self._Buffer, self._Offset)
	self._Offset += 2
	return V
end

function ReaderClass.ReadU32(self: any): number
	local V = buffer.readu32(self._Buffer, self._Offset)
	self._Offset += 4
	return V
end

function ReaderClass.ReadI32(self: any): number
	local V = buffer.readi32(self._Buffer, self._Offset)
	self._Offset += 4
	return V
end

function ReaderClass.ReadF32(self: any): number
	local V = buffer.readf32(self._Buffer, self._Offset)
	self._Offset += 4
	return V
end

function ReaderClass.ReadF64(self: any): number
	local V = buffer.readf64(self._Buffer, self._Offset)
	self._Offset += 8
	return V
end

function ReaderClass.ReadBool(self: any): boolean
	return self:ReadU8() ~= 0
end

function ReaderClass.ReadString(self: any): string
	local ByteLen = self:ReadU16()
	if ByteLen == 0 then
		return ""
	end
	local V = buffer.readstring(self._Buffer, self._Offset, ByteLen)
	self._Offset += ByteLen
	return V
end

function ReaderClass.ReadVector3(self: any): Vector3
	local X = buffer.readf32(self._Buffer, self._Offset)
	local Y = buffer.readf32(self._Buffer, self._Offset + 4)
	local Z = buffer.readf32(self._Buffer, self._Offset + 8)
	self._Offset += 12
	return Vector3.new(X, Y, Z)
end

function ReaderClass.ReadColor3(self: any): Color3
	local R = buffer.readu8(self._Buffer, self._Offset)
	local G = buffer.readu8(self._Buffer, self._Offset + 1)
	local B = buffer.readu8(self._Buffer, self._Offset + 2)
	self._Offset += 3
	return Color3.fromRGB(R, G, B)
end

function ReaderClass.ReadCFrame(self: any): CFrame
	local Pos = self:ReadVector3()
	local AxisAngle = self:ReadVector3()
	local Angle = AxisAngle.Magnitude
	if Angle < 1e-6 then
		return CFrame.new(Pos)
	end
	return CFrame.fromAxisAngle(AxisAngle / Angle, Angle) + Pos
end

return Codec
