# A pretend website that sends files slowly, so the test has time to press Cancel.
pre() {
    FLDIR=$(mktemp -d)
    python3 -I "$HERE/../fake_flaky.py" 18204 slow >"$FLDIR/slow.out" 2>&1 &
    FL1=$!
    for __ in $(seq 1 40); do grep -q READY "$FLDIR/slow.out" 2>/dev/null && break; sleep 0.1; done
    export KINDLEOS_FLAKY_SHA=$(awk '/READY/{print $2}' "$FLDIR/slow.out")
}
post() { kill "$FL1" 2>/dev/null; rm -rf "$FLDIR"; }
