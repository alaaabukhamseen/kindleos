package.path = "kindleos.koplugin/?.lua;" .. package.path
local Pb = require("kindleos.tv.pb")
local Der = require("kindleos.tv.der")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local function hex(s) return (s:gsub(".", function(c) return string.format("%02x", c:byte()) end)) end
local function unhex(h) return (h:gsub("%x%x", function(x) return string.char(tonumber(x, 16)) end)) end

-- varints (known values from the protobuf documentation)
check("varint 0", hex(Pb.varint(0)), "00")
check("varint 1", hex(Pb.varint(1)), "01")
check("varint 127", hex(Pb.varint(127)), "7f")
check("varint 128", hex(Pb.varint(128)), "8001")
check("varint 150", hex(Pb.varint(150)), "9601")
check("varint 200", hex(Pb.varint(200)), "c801")
check("varint 300", hex(Pb.varint(300)), "ac02")
check("varint 65537", hex(Pb.varint(65537)), "818004")
local v, nxt = Pb.read_varint(unhex("ac02ff"), 1)
check("read 300", v, 300); check("read next", nxt, 3)
check("read cut off", Pb.read_varint(unhex("ac"), 1), nil)
check("read too long", Pb.read_varint(unhex("ffffffffffffffffffff01"), 1), nil)
check("read at offset", (Pb.read_varint(unhex("00ac02"), 2)), 300)
check("big number survives", select(1, Pb.read_varint(Pb.varint(2 ^ 40 + 5), 1)), 2 ^ 40 + 5)

-- fields
check("field varint", hex(Pb.field_varint(1, 150)), "089601") -- the example from the protobuf documentation
check("field bytes", hex(Pb.field_bytes(2, "testing")), "120774657374696e67")
check("framed", hex(Pb.frame("abc")), "03616263")
local f = Pb.decode(unhex("089601120774657374696e67"))
check("decode count", #f, 2)
check("decode number", Pb.get(f, 1), 150)
check("decode text", Pb.get(f, 2), "testing")
check("missing field", Pb.get(f, 9), nil)
check("empty message", #Pb.decode(""), 0)
check("fixed32 is skipped over, not misread", #Pb.decode(unhex("0d01020304" .. "1001")), 2)
check("fixed64 too", Pb.get(Pb.decode(unhex("090102030405060708" .. "1001")), 2), 1)
check("cut off value", Pb.decode(unhex("0896")), nil)
check("length past the end", Pb.decode(unhex("120774657374")), nil)
check("field number zero", Pb.decode(unhex("0001")), nil)
check("groups are refused", Pb.decode(unhex("0b")), nil)
check("junk does not crash", (Pb.decode(string.rep("\255", 40))), nil)

-- framing from a stream
local a, rest = Pb.take_frame(unhex("0361626304"))
check("first frame", a, "abc"); check("the rest is kept", hex(rest), "04")
local m, buf = Pb.take_frame("\4ab")
check("half a frame waits", m, nil); check("and keeps the bytes", buf, "\4ab")
local e1, e2, why = Pb.take_frame(unhex("ffffffffff0f"))
check("an absurd length is refused", e1 == nil and e2 == nil and why ~= nil, true)
check("nothing at all waits", select(2, Pb.take_frame("")), "")

-- certificates: the modulus must match what OpenSSL says about the test certificate
local pem = io.open("tests/data/test_cert.pem"):read("*a")
local want = io.open("tests/data/test_cert.modulus"):read("*a"):gsub("%s+", ""):lower()
local n, ex = Der.rsa_public_from_pem(pem)
check("modulus found", n ~= nil, true)
check("modulus is 2048 bits", n and #n, 256)
check("modulus matches OpenSSL", n and hex(n), want)
check("exponent is 65537", ex and hex(ex), "010001")
check("not a PEM", select(2, Der.rsa_public_from_pem("hello")), "not a PEM certificate")
check("not a certificate", select(2, Der.rsa_public("\1\2\3")), "not a certificate")
check("empty", select(2, Der.rsa_public("")), "not a certificate")
local der = Der.pem_to_der(pem)
check("truncated certificate does not crash", Der.rsa_public(der:sub(1, 200)), nil)
check("garbage inside does not crash", (Der.rsa_public("\48\130\1\0" .. string.rep("\255", 256))), nil)
check("base64 plain", Der.unbase64("TWFu"), "Man")
check("base64 one pad", Der.unbase64("TWE="), "Ma")
check("base64 two pads", Der.unbase64("TQ=="), "M")
check("base64 empty", Der.unbase64(""), "")
check("base64 bad length", Der.unbase64("TWF"), nil)
check("base64 bad character", Der.unbase64("TW!u"), nil)
check("base64 pad in the middle", Der.unbase64("TQ==TWFu"), nil)
check("bad base64 characters are refused", Der.pem_to_der("-----BEGIN CERTIFICATE-----\n!!!\n-----END CERTIFICATE-----"), nil)

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
