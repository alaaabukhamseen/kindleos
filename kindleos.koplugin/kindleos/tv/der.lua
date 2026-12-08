-- Reads the RSA public key (modulus and exponent) out of a certificate. Pairing with the TV needs both for the
-- TV's certificate and for our own. Plain Lua apart from the base64 decoder (luasocket's mime, which KOReader ships).
local Der = {}

--- One element at pos: returns tag, first content byte, last content byte, position after the element.
local function tlv(s, pos)
    local tag, len = s:byte(pos), s:byte(pos + 1)
    if not tag or not len then return nil end
    local start = pos + 2
    if len >= 0x80 then
        local n = len - 0x80
        if n < 1 or n > 3 then return nil end
        len = 0
        for i = 1, n do
            local b = s:byte(pos + 1 + i)
            if not b then return nil end
            len = len * 256 + b
        end
        start = pos + 2 + n
    end
    local last = start + len - 1
    if last > #s then return nil end
    return tag, start, last, last + 1
end

--- All the elements directly inside the constructed element that has content start..last.
local function children(s, start, last)
    local list, pos = {}, start
    while pos <= last do
        local tag, a, b, nxt = tlv(s, pos)
        if not tag then return nil end
        list[#list + 1] = { tag = tag, a = a, b = b }
        pos = nxt
    end
    return list
end

local function unsigned(bytes)
    -- an ASN.1 INTEGER has a leading zero byte when its top bit is set
    if #bytes > 1 and bytes:byte(1) == 0 then return bytes:sub(2) end
    return bytes
end

local RSA_OID = "\42\134\72\134\247\13\1\1\1" -- 1.2.840.113549.1.1.1

--- The PEM text of a certificate as raw DER bytes, or nil.
function Der.pem_to_der(pem)
    if type(pem) ~= "string" then return nil end
    local body = pem:match("%-%-%-%-%-BEGIN CERTIFICATE%-%-%-%-%-(.-)%-%-%-%-%-END CERTIFICATE%-%-%-%-%-")
    if not body then return nil end
    body = body:gsub("%s+", "")
    if body == "" or body:find("[^%w%+/=]") then return nil end
    return Der.unbase64(body)
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_VALUE = {}
for i = 1, #B64 do B64_VALUE[B64:byte(i)] = i - 1 end

--- Decode base64 text (no spaces). Returns the bytes, or nil when it is not valid base64.
function Der.unbase64(text)
    if #text % 4 ~= 0 then return nil end
    local out = {}
    for i = 1, #text, 4 do
        local c1, c2, c3, c4 = text:byte(i, i + 3)
        local v1, v2 = B64_VALUE[c1], B64_VALUE[c2]
        local pad3, pad4 = c3 == 61, c4 == 61
        local v3, v4 = B64_VALUE[c3] or (pad3 and 0), B64_VALUE[c4] or (pad4 and 0)
        if not (v1 and v2 and v3 and v4) then return nil end
        if (pad3 and not pad4) or ((pad3 or pad4) and i + 3 ~= #text) then return nil end
        local n = ((v1 * 64 + v2) * 64 + v3) * 64 + v4
        local b1, b2, b3 = math.floor(n / 65536), math.floor(n / 256) % 256, n % 256
        out[#out + 1] = pad3 and string.char(b1) or pad4 and string.char(b1, b2) or string.char(b1, b2, b3)
    end
    return table.concat(out)
end

--- Modulus and exponent (big endian bytes, no leading zero) of the RSA key in a DER certificate.
--- Returns modulus, exponent; or nil and a reason.
function Der.rsa_public(der)
    local tag, a, b = tlv(der, 1)
    if tag ~= 0x30 then return nil, "not a certificate" end
    local top = children(der, a, b)
    if not top or not top[1] or top[1].tag ~= 0x30 then return nil, "not a certificate" end
    local tbs = children(der, top[1].a, top[1].b)
    if not tbs then return nil, "not a certificate" end
    local index = (tbs[1] and tbs[1].tag == 0xA0) and 7 or 6 -- the key follows version?, serial, algorithm, issuer, dates, subject
    local spki = tbs[index]
    if not spki or spki.tag ~= 0x30 then return nil, "no public key" end
    local parts = children(der, spki.a, spki.b)
    if not parts or #parts < 2 or parts[1].tag ~= 0x30 or parts[2].tag ~= 0x03 then return nil, "no public key" end
    local alg = children(der, parts[1].a, parts[1].b)
    if not alg or not alg[1] or alg[1].tag ~= 0x06 or der:sub(alg[1].a, alg[1].b) ~= RSA_OID then
        return nil, "the certificate does not hold an RSA key"
    end
    -- BIT STRING: one byte for unused bits (0), then the RSAPublicKey sequence
    if der:byte(parts[2].a) ~= 0 then return nil, "no public key" end
    local seq_tag, sa, sb = tlv(der, parts[2].a + 1)
    if seq_tag ~= 0x30 then return nil, "no public key" end
    local ints = children(der, sa, sb)
    if not ints or #ints < 2 or ints[1].tag ~= 0x02 or ints[2].tag ~= 0x02 then return nil, "no public key" end
    return unsigned(der:sub(ints[1].a, ints[1].b)), unsigned(der:sub(ints[2].a, ints[2].b))
end

--- Same, from the PEM text of the certificate.
function Der.rsa_public_from_pem(pem)
    local der = Der.pem_to_der(pem)
    if not der then return nil, "not a PEM certificate" end
    return Der.rsa_public(der)
end

return Der
