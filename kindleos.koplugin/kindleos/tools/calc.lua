-- The calculator's brain: reads an expression like "2+3×(4-1)" and works it out. It never runs the text as code:
-- it has its own small reader, so nothing typed can do anything but arithmetic.
local Calc = {}

local FUNCS = {
    sqrt = math.sqrt, ["√"] = math.sqrt, ln = math.log, log = function(x) return math.log(x) / math.log(10) end,
    exp = math.exp, abs = math.abs, floor = math.floor, ceil = math.ceil,
}
-- trig works in degrees or radians (opts.degrees)
local TRIG = { sin = math.sin, cos = math.cos, tan = math.tan, asin = math.asin, acos = math.acos, atan = math.atan }
local CONST = { ["π"] = math.pi, pi = math.pi, e = math.exp(1) }

local function fail(msg) error({ calc = msg }, 0) end

--- Split the text into tokens: { t = "num", v = 3.5 } / { t = "op", v = "+" } / { t = "name", v = "sin" }
local function tokens(s)
    local out, i = {}, 1
    s = s:gsub("×", "*"):gsub("÷", "/"):gsub("−", "-"):gsub("–", "-"):gsub("%s+", "")
    while i <= #s do
        local c = s:sub(i, i)
        local num = s:match("^%d+%.?%d*", i) or s:match("^%.%d+", i)
        if num then
            -- scientific notation as the calculator itself prints it: 1.5e20, 2e-3
            local exp = s:match("^[eE][%+%-]?%d+", i + #num)
            if exp then
                -- "2e" followed by digits is a number only if what follows is not a name ("2e3" yes, "2exp" no)
                num = num .. exp
            end
            if s:sub(i + #num, i + #num) == "." then fail("Invalid decimal number") end
            out[#out + 1] = { t = "num", v = tonumber(num) }
            i = i + #num
        elseif c:find("[%+%-%*/%^%%!(),]") then
            out[#out + 1] = { t = "op", v = c }; i = i + 1
        elseif s:sub(i, i + 2) == "√" then
            out[#out + 1] = { t = "name", v = "√" }; i = i + 3
        elseif s:sub(i, i + 1) == "π" then
            out[#out + 1] = { t = "name", v = "π" }; i = i + 2
        elseif c:find("%a") then
            local name = s:match("^%a+", i)
            out[#out + 1] = { t = "name", v = name:lower() }; i = i + #name
        else
            fail("Unexpected: " .. c)
        end
    end
    return out
end

local function factorial(x)
    if x < 0 or x ~= math.floor(x) then fail("Factorial needs 0 or a whole number") end
    if x > 170 then fail("Too big") end
    local r = 1
    for k = 2, x do r = r * k end
    return r
end

--- Work out `text`. opts: degrees (trig in degrees), ans (value of "ans"). Returns the number, or nil and a message.
function Calc.eval(text, opts)
    opts = opts or {}
    local ok, res = pcall(function()
        local toks = tokens(text)
        if #toks == 0 then fail("") end
        local pos = 1
        local function peek() return toks[pos] end
        local function is_op(v) local t = toks[pos]; return t and t.t == "op" and t.v == v end
        local expr

        local function primary()
            local t = toks[pos]
            if not t then fail("Incomplete") end
            if t.t == "num" then pos = pos + 1; return t.v end
            if t.t == "op" and t.v == "(" then
                pos = pos + 1
                local v = expr()
                if is_op(")") then pos = pos + 1 end -- a missing ")" at the end is closed for you
                return v
            end
            if t.t == "name" then
                pos = pos + 1
                if t.v == "ans" then return opts.ans or 0 end
                if CONST[t.v] then return CONST[t.v] end
                local f = FUNCS[t.v] or TRIG[t.v]
                if not f then fail("Unknown: " .. t.v) end
                local arg
                if is_op("(") then arg = primary()
                else arg = primary() end
                if TRIG[t.v] then
                    local inverse = t.v:sub(1, 1) == "a"
                    if inverse then
                        local r = f(arg)
                        return opts.degrees == false and r or math.deg(r)
                    end
                    if opts.degrees ~= false then arg = math.rad(arg) end
                    local r = f(arg)
                    if t.v == "tan" and math.abs(r) > 1e14 then fail("Undefined") end
                    -- sin(180°) is 0, not 1.2e-16
                    if math.abs(r) < 1e-14 then r = 0 end
                    return r
                end
                if (t.v == "sqrt" or t.v == "√") and arg < 0 then fail("Not a real number") end
                if (t.v == "ln" or t.v == "log") and arg <= 0 then fail("Not a real number") end
                return f(arg)
            end
            fail("Unexpected: " .. tostring(t.v))
        end

        local function postfix()
            local v = primary()
            while true do
                if is_op("%") then pos = pos + 1; v = v / 100
                elseif is_op("!") then pos = pos + 1; v = factorial(v)
                else break end
            end
            return v
        end

        local unary
        local function power()
            local base = postfix()
            if is_op("^") then
                pos = pos + 1
                local e = unary() -- right to left, and 2^-1 works
                local r = base ^ e
                if r ~= r then fail("Not a real number") end
                return r
            end
            return base
        end
        function unary()
            if is_op("-") then pos = pos + 1; return -unary() end
            if is_op("+") then pos = pos + 1; return unary() end
            return power()
        end

        local function term()
            local v = unary()
            while true do
                local t = peek()
                if is_op("*") then pos = pos + 1; v = v * unary()
                elseif is_op("/") then
                    pos = pos + 1
                    local d = unary()
                    if d == 0 then fail("Cannot divide by zero") end
                    v = v / d
                elseif t and (t.t == "num" or t.t == "name" or (t.t == "op" and t.v == "(")) then
                    v = v * unary() -- 2(3), 2π, 3sin(30)
                else break end
            end
            return v
        end
        function expr()
            local v = term()
            while true do
                if is_op("+") then pos = pos + 1; v = v + term()
                elseif is_op("-") then pos = pos + 1; v = v - term()
                else break end
            end
            return v
        end

        local v = expr()
        if pos <= #toks then fail("Unexpected: " .. tostring(toks[pos].v)) end
        if v ~= v then fail("Not a number") end
        if v == math.huge or v == -math.huge then fail("Too big") end
        return v
    end)
    if ok then return res end
    if type(res) == "table" and res.calc then return nil, res.calc end
    return nil, "Error"
end

--- A number as the calculator shows it: up to 12 digits, no 0.30000000000000004, no trailing zeros.
function Calc.format(v)
    if v == 0 then return "0" end -- also turns -0 into 0
    local s = string.format("%.12g", v)
    if s:find("e") then
        local m, ex = s:match("^(.-)e([%+%-]%d+)$")
        ex = tonumber(ex)
        s = m .. "e" .. ex
    end
    return s
end

return Calc
