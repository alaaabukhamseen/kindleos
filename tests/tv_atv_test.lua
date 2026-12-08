package.path = "kindleos.koplugin/?.lua;" .. package.path
local Atv = require("kindleos.tv.atv")
local Pb = require("kindleos.tv.pb")
local failures, checks = 0, 0
local function check(name, got, want)
    checks = checks + 1
    if got ~= want then failures = failures + 1; print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want))) end
end
local function hex(s) return (s:gsub(".", function(c) return string.format("%02x", c:byte()) end)) end

-- the exact bytes (worked out by hand from the protocol's .proto files)
check("pairing request", hex(Atv.pairing_request()), "080210c8015215" .. "0a0961747672656d6f7465" .. "12084b696e646c654f53")
check("pairing options", hex(Atv.pairing_options()), "080210c801a201" .. "08" .. "0a04" .. "08031006" .. "1801")
check("pairing configuration", hex(Atv.pairing_configuration()), "080210c801f201" .. "08" .. "0a04" .. "08031006" .. "1001")
check("pairing secret", hex(Atv.pairing_secret(("\1"):rep(32))), "080210c801c20222" .. "0a20" .. ("01"):rep(32))
check("key: volume up, normal press", hex(Atv.key_message(Atv.KEY.VOLUME_UP)), "52040818" .. "1003")
check("key: up arrow", hex(Atv.key_message(Atv.KEY.UP)), "520408131003")
check("key: power", hex(Atv.key_message(Atv.KEY.POWER)), "5204081a1003")
check("key: mute is above 127", hex(Atv.key_message(Atv.KEY.MUTE)), "5205" .. "08a401" .. "1003")
check("set active", hex(Atv.set_active_reply(611)), "1203" .. "08e304")
check("ping answer", hex(Atv.ping_reply(7)), "4a020807")
check("ping answer with nothing", hex(Atv.ping_reply(0)), "4a00")
check("configure reply", hex(Atv.configure_reply(611)),
    "0a1c" .. "08e304" .. "1217" .. "1801" .. "220131" .. "2a0961747672656d6f7465" .. "3205312e302e30")
check("our features: ping key power volume app-link", Atv.FEATURES, 611)

-- what the TV sends
local function outer(body, status) return Pb.field_varint(1, 2) .. Pb.field_varint(2, status or 200) .. body end
check("pairing ack", (Atv.read_pairing(outer(Pb.field_bytes(11, "")))), "request_ack")
check("pairing options from the TV", (Atv.read_pairing(outer(Pb.field_bytes(20, Pb.field_varint(3, 2))))), "options")
check("config ack", (Atv.read_pairing(outer(Pb.field_bytes(31, "")))), "configuration_ack")
check("secret ack", (Atv.read_pairing(outer(Pb.field_bytes(41, Pb.field_bytes(1, "x"))))), "secret_ack")
check("an error status", (Atv.read_pairing(outer(Pb.field_bytes(11, ""), 402))), "error")
check("the status is passed along", select(2, Atv.read_pairing(outer("", 402))), 402)
check("unknown pairing message", (Atv.read_pairing(outer(Pb.field_bytes(99, "")))), "unknown")
check("garbage is not a pairing message", (Atv.read_pairing("\255\255")), nil)

local m = Atv.read_remote(Pb.field_bytes(1, Pb.field_varint(1, 623) .. Pb.field_bytes(2, Pb.field_bytes(1, "Model"))))
check("configure", m.kind, "configure"); check("features", m.features, 623)
check("set active", Atv.read_remote(Pb.field_bytes(2, Pb.field_varint(1, 622))).kind, "set_active")
local ping = Atv.read_remote(Pb.field_bytes(8, Pb.field_varint(1, 12) .. Pb.field_varint(2, 3)))
check("ping", ping.kind, "ping"); check("ping value", ping.value, 12)
check("ping without a value", Atv.read_remote(Pb.field_bytes(8, "")).value, 0)
local start = Atv.read_remote(Pb.field_bytes(40, Pb.field_varint(1, 1)))
check("start", start.kind, "start"); check("started", start.started, true)
check("not started", Atv.read_remote(Pb.field_bytes(40, "")).started, false)
check("volume info is recognised", Atv.read_remote(Pb.field_bytes(50, Pb.field_varint(6, 100))).kind, "volume")
check("error", Atv.read_remote(Pb.field_bytes(3, Pb.field_varint(1, 1))).kind, "error")
check("something else", Atv.read_remote(Pb.field_bytes(90, "x")).kind, "other")
check("empty message", Atv.read_remote("").kind, "other")
check("garbage", (Atv.read_remote("\255")), nil)

-- the pairing code
local pem = io.open("tests/data/test_cert.pem"):read("*a")
local Der = require("kindleos.tv.der")
local der = Der.pem_to_der(pem)
local n, e = Der.rsa_public(der)
local seen
local function stub(first)
    return function(data) seen = data; return string.char(first) .. ("x"):rep(31) end
end
local secret = Atv.pairing_secret_for("AB1234", pem, der, stub(0xAB))
check("a matching code gives the secret", secret and #secret, 32)
check("the hash covers both keys, then the code", seen, n .. e .. n .. e .. "\18\52")
check("lower case and spaces are fine", (Atv.pairing_secret_for(" ab 12 34 ", pem, der, stub(0xAB))) ~= nil, true)
check("a wrong first byte is refused", (Atv.pairing_secret_for("AC1234", pem, der, stub(0xAB))), nil)
check("the message says so", select(2, Atv.pairing_secret_for("AC1234", pem, der, stub(0xAB))):find("does not match") ~= nil, true)
check("too short", (Atv.pairing_secret_for("AB12", pem, der, stub(0xAB))), nil)
check("not hex", (Atv.pairing_secret_for("AB12ZZ", pem, der, stub(0xAB))), nil)
check("a number is not a code", (Atv.pairing_secret_for(123456, pem, der, stub(0xAB))), nil)
check("a broken own certificate is reported", select(2, Atv.pairing_secret_for("AB1234", "junk", der, stub(0xAB))):find("certificate") ~= nil, true)
check("a broken TV certificate is reported", select(2, Atv.pairing_secret_for("AB1234", pem, "junk", stub(0xAB))):find("certificate") ~= nil, true)

-- only home addresses
for __, ok in ipairs({ "192.168.1.50", "192.168.0.1", "10.0.0.7", "10.255.255.254", "172.16.0.1", "172.31.9.9" }) do check("accepted " .. ok, Atv.is_home_address(ok), true) end
for __, bad in ipairs({ "8.8.8.8", "1.1.1.1", "172.15.0.1", "172.32.0.1", "192.169.1.1", "127.0.0.1", "169.254.1.1", "192.168.1", "192.168.1.256",
    "192.168.1.5.6", "192.168.001.5", "tv.local", "", "192.168.1.5/x", "192.168.1.5 ", "192.168.1.5:6466", "http://192.168.1.5", "-1.2.3.4" }) do
    check("refused " .. bad, Atv.is_home_address(bad), false)
end
check("not a string", Atv.is_home_address(nil), false)

print(string.format("%d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
