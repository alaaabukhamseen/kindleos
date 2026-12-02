-- Spin the wheel: the rules. n options sit around a circle, the pointer is at the top, the wheel turns clockwise.
-- Wheel angles are measured clockwise from the top; option i covers [(i-1), i) x (a full turn / n).
local Wheel = {}

Wheel.MAX_OPTIONS, Wheel.MAX_LENGTH = 12, 24
Wheel.TWO_PI = 2 * math.pi

--- One option per line, trimmed; empty lines dropped; long ones cut; at most 12. Returns the list.
function Wheel.parse(text)
    local out = {}
    for line in tostring(text or ""):gmatch("[^\r\n]+") do
        local s = line:gsub("^%s+", ""):gsub("%s+$", "")
        if s ~= "" then
            -- cut at a whole letter (Arabic and other letters take 2 or 3 bytes)
            if #s > Wheel.MAX_LENGTH then
                s = s:sub(1, Wheel.MAX_LENGTH)
                while #s > 0 and s:byte(#s) >= 0x80 and s:byte(#s) < 0xC0 do s = s:sub(1, #s - 1) end
                if #s > 0 and s:byte(#s) >= 0xC0 then s = s:sub(1, #s - 1) end
            end
            out[#out + 1] = s
            if #out >= Wheel.MAX_OPTIONS then break end
        end
    end
    return out
end

--- Which option is under the pointer when the wheel has turned `rotation` radians clockwise (1..n).
function Wheel.segment_at(rotation, n)
    local a = (-rotation) % Wheel.TWO_PI
    local i = math.floor(a / (Wheel.TWO_PI / n)) + 1
    return math.min(i, n)
end

--- The total rotation that ends with option `target` under the pointer, after `turns` whole turns.
--- `inside` (0.1 to 0.9) is where in the option the pointer lands.
function Wheel.rotation_for(target, n, inside, turns)
    local seg = Wheel.TWO_PI / n
    return Wheel.TWO_PI * turns - (target - 1 + inside) * seg
end

--- Pick a result with `random()` (a function giving [0,1)). Returns target, final rotation.
function Wheel.spin(n, random)
    local target = math.floor(random() * n) + 1
    local inside = 0.15 + 0.7 * random()
    local turns = 3 + math.floor(random() * 3)
    return target, Wheel.rotation_for(target, n, inside, turns)
end

--- The rotations to show on the way: fast at first, slowing down, ending exactly at `final`.
function Wheel.frames(final, count)
    local out = {}
    for i = 1, count do
        local t = i / count
        out[i] = final * (1 - (1 - t) ^ 3)
    end
    return out
end

return Wheel
