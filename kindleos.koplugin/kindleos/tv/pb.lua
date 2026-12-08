-- A very small protocol buffers reader/writer: just enough for the TV remote messages. Plain Lua, no KOReader needed.
-- Numbers are Lua doubles, so values up to 2^53 are exact (all the fields used here are far smaller).
local Pb = {}

local MAX_MESSAGE = 65536 -- no message the TV sends is anywhere near this

--- A number as a protobuf varint.
function Pb.varint(n)
    local out = {}
    while n >= 128 do
        out[#out + 1] = string.char(n % 128 + 128)
        n = math.floor(n / 128)
    end
    out[#out + 1] = string.char(n)
    return table.concat(out)
end

--- Read a varint from s at pos. Returns value, next position; or nil when it is cut off or longer than 10 bytes.
function Pb.read_varint(s, pos)
    local value, scale = 0, 1
    for i = 0, 9 do
        local b = s:byte(pos + i)
        if not b then return nil end
        value = value + (b % 128) * scale
        if b < 128 then return value, pos + i + 1 end
        scale = scale * 128
    end
    return nil
end

--- Field number `num` holding a number.
function Pb.field_varint(num, value) return Pb.varint(num * 8) .. Pb.varint(value) end

--- Field number `num` holding bytes, a string, or an inner message.
function Pb.field_bytes(num, bytes) return Pb.varint(num * 8 + 2) .. Pb.varint(#bytes) .. bytes end

--- A message with its length in front, as sent on the wire.
function Pb.frame(message) return Pb.varint(#message) .. message end

--- Split a message into its fields: a list of { num =, wire =, value = }. Wire 0 gives a number; 2, 1 and 5 give a string.
--- Returns nil and a reason when the bytes are not a well formed message.
function Pb.decode(s)
    local fields, pos = {}, 1
    while pos <= #s do
        local key
        key, pos = Pb.read_varint(s, pos)
        if not key then return nil, "cut off in a field key" end
        local num, wire = math.floor(key / 8), key % 8
        if num < 1 then return nil, "bad field number" end
        if wire == 0 then
            local v
            v, pos = Pb.read_varint(s, pos)
            if not v then return nil, "cut off in a number" end
            fields[#fields + 1] = { num = num, wire = 0, value = v }
        elseif wire == 2 then
            local len
            len, pos = Pb.read_varint(s, pos)
            if not len then return nil, "cut off in a length" end
            if pos + len - 1 > #s then return nil, "a field runs past the end" end
            fields[#fields + 1] = { num = num, wire = 2, value = s:sub(pos, pos + len - 1) }
            pos = pos + len
        elseif wire == 1 or wire == 5 then
            local len = wire == 1 and 8 or 4
            if pos + len - 1 > #s then return nil, "a field runs past the end" end
            fields[#fields + 1] = { num = num, wire = wire, value = s:sub(pos, pos + len - 1) }
            pos = pos + len
        else
            return nil, "unsupported wire type " .. wire
        end
    end
    return fields
end

--- The first value of field `num`, or nil.
function Pb.get(fields, num)
    for __, f in ipairs(fields) do if f.num == num then return f.value, f.wire end end
end

--- Take one framed message off the front of buffer. Returns message, rest; or nil, buffer when more bytes are needed;
--- or nil, nil, reason when the length is absurd.
function Pb.take_frame(buffer)
    local len, pos = Pb.read_varint(buffer, 1)
    if not len then
        if #buffer >= 10 then return nil, nil, "bad length" end
        return nil, buffer
    end
    if len > MAX_MESSAGE then return nil, nil, "message too big" end
    if #buffer - pos + 1 < len then return nil, buffer end
    return buffer:sub(pos, pos + len - 1), buffer:sub(pos + len)
end

return Pb
