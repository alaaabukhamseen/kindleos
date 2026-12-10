# Starts a pretend website that cuts big downloads short (tests/fake_flaky.py), one that does not do ranges, on 2 ports.
pre() {
    FLDIR=$(mktemp -d)
    python3 -I "$HERE/../fake_flaky.py" 18201 cut >"$FLDIR/cut.out" 2>&1 &
    FL1=$!
    python3 -I "$HERE/../fake_flaky.py" 18202 whole >"$FLDIR/whole.out" 2>&1 &
    FL2=$!
    python3 -I "$HERE/../fake_flaky.py" 18203 pieces >"$FLDIR/pieces.out" 2>"$FLDIR/pieces.err" &
    FL3=$!
    export KINDLEOS_PIECES_LOG=$FLDIR/pieces.err
    for __ in $(seq 1 40); do grep -q READY "$FLDIR/cut.out" 2>/dev/null && grep -q READY "$FLDIR/whole.out" 2>/dev/null && grep -q READY "$FLDIR/pieces.out" 2>/dev/null && break; sleep 0.1; done
    export KINDLEOS_FLAKY_SHA=$(awk '/READY/{print $2}' "$FLDIR/cut.out")
}
post() { kill "$FL1" "$FL2" "$FL3" 2>/dev/null; rm -rf "$FLDIR"; }
