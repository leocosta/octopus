#!/usr/bin/env bash
# tests/test_investigate.sh — octopus investigate: exports → findings → report.
set -uo pipefail   # not -e: a failing check must not abort the suite

OCTOPUS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=./lib/assert.sh
source "$OCTOPUS_DIR/tests/lib/assert.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
LOGS="$WORK/logs"; REPO="$WORK/shop"; mkdir -p "$LOGS" "$REPO"; git -C "$REPO" init -q
export IV_BASE="$WORK/store" IV_GEO_DIR="$WORK/no-geo"
python3 "$OCTOPUS_DIR/tests/lib/investigate_logs.py" "$LOGS" || exit 1

iv() { ( cd "$REPO" && bash "$OCTOPUS_DIR/cli/octopus.sh" investigate "$@" ); }
# run <file> [options] — the output of a run; LAST is its directory.
run() { OUTPUT="$(iv run "$@" 2>&1)"; local rc=$?; LAST="$(sed -n 's/^investigation|[^|]*|//p' <<<"$OUTPUT")"; return $rc; }
verdict() { sed -n 's/^verdict|\([^|]*\)|.*/\1/p' <<<"$OUTPUT"; }
field() { python3 -I -c 'import json,sys; f=json.load(open(sys.argv[1])); print(eval(sys.argv[2], {"f": f}))' "$LAST/findings.json" "$1"; }

# --- the labelled set: neither kind of mistake -------------------------------
for file in "$LOGS"/attack-*.ndjson; do
  name="$(basename "$file" .ndjson)"; run "$file"
  check "$name: reported as a likely attack (got: $(verdict))" test "$(verdict)" = "likely attack"
done
for file in "$LOGS"/legit-*.ndjson; do
  name="$(basename "$file" .ndjson)"; run "$file"
  check "$name: not reported as an attack (got: $(verdict))" test -n "$(verdict)" -a "$(verdict)" != "likely attack"
done
for name in polling retry office; do
  run "$LOGS/legit-$name.ndjson"
  check "legit-$name: explained as likely legitimate (got: $(verdict))" test "$(verdict)" = "likely legitimate"
done
run "$LOGS/slow-slow.ndjson"
check "an attack below every limit stays inconclusive" test "$(verdict)" = "inconclusive"
check "no signal is not presented as proof"            contains "does not prove" "$(cat "$LAST/report.html")"

# --- signals ----------------------------------------------------------------
t_signal() { run "$LOGS/attack-$1.ndjson"; contains "|$2|" "$OUTPUT"; }
check "stuffing raises credential-stuffing"      t_signal stuffing credential-stuffing
check "stuffing lists the accounts to check"     has_re '^check-first\|E[0-9]+\|user-[0-9]+, user-[0-9]+, user-[0-9]+$' echo "$OUTPUT"
check "many addresses on one account raise distributed-brute-force" t_signal distributed distributed-brute-force
check "consecutive ids raise enumeration"        t_signal enumeration enumeration
check "a route scan raises resource-burst"       t_signal route-scan resource-burst
t_check_first() { run "$LOGS/attack-brute-force-in.ndjson"; contains "check-first|" "$OUTPUT"; }
check "a login after many failures is listed first" t_check_first

for name in not-a-login-preflight not-a-login-recovery not-a-login-sign-up not-a-login-other-step sign-up-errors; do
  run "$LOGS/$name.ndjson"
  check "$name: no login is reported as accepted" lacks "check-first|" echo "$OUTPUT"
done

# --- every export gives the same answer --------------------------------------
summary_of() { field '(f["verdict"], f["period"]["events"], sorted((e["signal"], e["measured"], e["total"]) for e in f["evidence"]))'; }
run "$LOGS/attack-stuffing.ndjson"; WANT="$(summary_of)"
for file in loki.json logcli.jsonl axiom.json axiom-legacy.json datadog.ndjson; do
  run "$LOGS/$file"
  check "$file gives the same findings as plain JSON lines" test "$(summary_of)" = "$WANT"
done
run "$LOGS/access.log"
check "an access log reaches the same verdict" test "$(verdict)" = "likely attack"
t_gap() { run "$LOGS/$1"; contains "$2" "$OUTPUT"; }
check "a partial Axiom result is reported"      t_gap axiom-legacy.json "marked the result as partial"
check "a cut Datadog export is reported"        t_gap datadog-cut.ndjson "more results follow"
check "the Datadog host is not taken for a client" lacks "10.0.0.7" cat "$LAST/identities.json"

run "$LOGS/railway.jsonl"
check "a Railway export names the address and the user agent" test "$(field 'sorted(i["field"] for i in f["identification"])')" = "['clientUa', 'srcIp']"
check "an unknown account is not called a single one" contains "do not say which account" "$(field 'str(f["evidence"])')"
run "$LOGS/serilog.jsonl"
check "compact Serilog events are read"         test "$(field 'f["period"]["events"]')" -gt 100
check "events without a client are a gap"       contains "name no client" "$OUTPUT"

# --- origins that belong together ------------------------------------------------
for name in evade-shop evade-saas; do
  run "$LOGS/$name.ndjson"
  check "$name: a limited client that moves to fresh addresses is linked" contains "|limit-evasion|ip-01|3 addresses" "$OUTPUT"
  check "$name: with a scan it is an attack, with high confidence" contains "verdict|likely attack|high" "$OUTPUT"
done
run "$LOGS/evade-shop.ndjson"
check "sign-ups made by an attacker are listed"     test "$(grep -c '^registration|' <<<"$OUTPUT")" = 3
check "and open the report"                         contains "sign-up accepted" "$(cat "$LAST/report.html")"
run "$LOGS/evade-webhook-pool.ndjson"
check "a sender with several addresses is not an attack" test "$(verdict)" = inconclusive
run "$LOGS/evade-browser.ndjson"
check "a browser that everybody uses links nobody"  lacks "limit-evasion" echo "$OUTPUT"

run "$LOGS/sweeps-and-attack.ndjson"
check "scans that found nothing come after the attack" test "$(field 'f["clients"][0]["background"], [e["signal"] for e in f["evidence"]][0]')" = "(False, 'enumeration')"
check "and are counted together"                    contains "scans|9|" "$OUTPUT"
check "a few of them are enough as evidence"        test "$(field 'len([e for e in f["evidence"] if e["signal"]=="resource-burst"])')" = 5
run "$LOGS/sweeps-only.ndjson"
check "alone, they are called what they are"        contains "found nothing" "$(field 'f["reason"]')"

observed() { run "$LOGS/$1.ndjson"; field 'str([o for e in f["evidence"] for o in e["observations"]])'; }
check "changing user agent is an observation"       has "25 different user agents" observed agents-rotating
check "an office with many browsers is not"         lacks "user agents" observed agents-office
check "injection attempts are an observation"       has "4 calls carry an injection" observed inject
check "ordinary words are not"                      lacks "injection" observed inject-names

run "$LOGS/joins-campaign.ndjson"
check "many sign-ups alone could be a campaign"     test "$(verdict)" = inconclusive
check "and are reported"                            contains "|registration-surge|all clients|" "$OUTPUT"
run "$LOGS/joins-campaign.ndjson" --baseline "$LOGS/joins-usual.ndjson"
check "a campaign above the usual stays open"       test "$(verdict)" = inconclusive
run "$LOGS/joins-alone.ndjson" --baseline "$LOGS/joins-usual.ndjson"
check "above the usual, from addresses that only sign up, it is an attack" test "$(verdict)" = "likely attack"

# --- who made the call -------------------------------------------------------
run "$LOGS/proxy.ndjson"
check "a proxy address caps the confidence"     test "$(field 'f["confidence"]')" = low
check "and is reported as a gap"                contains "proxy's address" "$OUTPUT"
run "$LOGS/odd-names.ndjson" --map user=buyer_ref
check "an address is found by its shape"        test "$(field 'any(i["identity"]=="ip" and i["field"]=="origin" for i in f["identification"])')" = True
check "--map names the field to use"            test "$(field 'any(i["field"]=="buyer_ref" for i in f["identification"])')" = True
check "--map rejects an unknown identity"       has "takes user|session" iv run "$LOGS/access.log" --map planet=x
run "$LOGS/same-trace.ndjson"
check "one request id on every call hides nothing" test "$(summary_of)" = "$WANT"
run "$LOGS/two-lines.ndjson"
check "two log lines of a request count once"   test "$(field 'f["period"]["events"]')" = 20

# --- spread over many addresses ------------------------------------------------
wide() { run "$LOGS/$1.ndjson"; [[ "$(verdict)" == "$2" ]] && contains "|$3|all clients|" "$OUTPUT"; }
check "failed logins from rotating addresses are an attack"     wide wide-spray "likely attack" login-failure-surge
check "the same with nobody else signing in could be an outage" wide wide-spray-alone "inconclusive" login-failure-surge
check "a route scan from rotating addresses is an attack"       wide wide-scan "likely attack" missing-route-surge
check "people who mistype and retry are not an attack"          wide wide-mistyped "inconclusive" login-failure-surge
check "routes that used to work are not a scan"                 wide wide-broken-deploy "inconclusive" missing-route-surge
check "dead links followed by visitors are not a scan"          wide wide-dead-links "inconclusive" missing-route-surge
run "$LOGS/wide-spray.ndjson" --baseline "$LOGS/wide-spray.ndjson"
check "a usual number of failed logins is explained"            test "$(verdict)" != "likely attack"
run "$LOGS/attack-stuffing.ndjson"
check "one address is not reported again as all clients"        lacks "all clients" echo "$OUTPUT"
run "$LOGS/wide-spray.ndjson" --baseline "$LOGS/normal-one-client.ndjson"
check "one noisy client in the normal period explains no surge" test "$(verdict)" = "likely attack"
for name in wide-scan-one-bot scan-one-bot; do
  run "$LOGS/$name.ndjson"
  check "$name: one crawler name does not excuse a scan" test "$(verdict)" = "likely attack"
done
for name in fail failed; do
  run "$LOGS/trick-agent-$name.ndjson"
  check "a user agent '$name' does not hide failed logins" test "$(verdict)" = "likely attack"
done
run "$LOGS/names-in-long-words.ndjson"
check "names joined by other punctuation are masked" test -z "$(grep -liE 'john|doe' "$LAST/findings.json" "$LAST/report.html")"
run "$LOGS/trick-unclear-run.ndjson"
check "a login after unclear answers is still listed first" contains "check-first|" "$OUTPUT"
run "$LOGS/trick-url-in-text.ndjson"
check "an address repeated in the text is not a failure"    contains "check-first|" "$OUTPUT"
run "$LOGS/names-of-many-words.ndjson"
check "names of many words are masked" test -z "$(grep -liE 'silva|oliveira' "$LAST/findings.json" "$LAST/report.html")"
run "$LOGS/trick-agent-sign.ndjson"
check "a user agent cannot break the pairs of a line" contains "check-first|" "$OUTPUT"
for name in error-param agent-words; do
  run "$LOGS/trick-$name.ndjson"
  check "trick-$name: a login that worked is listed first" contains "check-first|" "$OUTPUT"
done
run "$LOGS/trick-long-agent.log"
check "a long user agent does not push the result out of sight" test "$(verdict)" = "likely attack"
for name in spaced huge open; do
  run "$LOGS/trick-agent-$name.log"
  check "a user agent ($name) does not hide the result" test "$(verdict)" = "likely attack"
done
run "$LOGS/trick-agent-message.ndjson"
check "a long user agent quoted in a message does not hide it" contains "check-first|" "$OUTPUT"
run "$LOGS/trick-agent-quote.ndjson"
check "an open quote in a user agent does not hide failures" test "$(verdict)" = "likely attack"
run "$LOGS/trick-agent-list.ndjson"
check "a user agent logged as a list is read whole" contains "check-first|" "$OUTPUT"
run "$LOGS/trick-cut-line.log"
check "pairs inside a cut user agent are not fields" test "$(field '[i["identity"] for i in f["identification"]]')" = "['agent']"
run "$LOGS/trick-overlap.ndjson"
check "client text that overlaps itself is hidden" contains "check-first|" "$OUTPUT"
t_near_match() { local start=$SECONDS; run "$LOGS/near-match.ndjson" && (( SECONDS - start < 5 )); }
check "client text that almost matches does not stall the analysis" t_near_match
t_many_names() { local start=$SECONDS; run "$LOGS/many-names.ndjson" && (( SECONDS - start < 10 )); }
check "names of many sizes do not stall the report"  t_many_names
hints() { run "$LOGS/$1.ndjson"; field 'sum(len(e["hints"]) for e in f["evidence"])'; }
check "the pace of an AI agent is noted"        test "$(hints rhythm-one)" -ge 1
check "a dashboard refreshing itself is not"    test "$(hints rhythm-dashboard)" = 0
run "$LOGS/tool-one-call.ndjson"
check "a known tool is reported"                contains "|known-tool|" "$OUTPUT"
check "but one call from it is not an attack"   test "$(verdict)" = "inconclusive"
run "$LOGS/tool-scan.ndjson"
check "a scan that names its tool says so"      contains "ARTEX" "$(field 'f["reason"]')"

# --- one account behaving unlike itself ------------------------------------------
changed() { run "$LOGS/account-$1.ndjson" --baseline "$LOGS/account-normal.ndjson"; contains "|account-change|" "$OUTPUT"; }
check "a known account with new address and routes is reported"  changed leaked
check "but that alone is not called an attack"                   test "$(verdict)" = "inconclusive"
check "a new user agent is mentioned"           contains "user agent" "$(field 'f["evidence"][0]["observations"]')"
check "only the unusual calls are quoted"       test "$(field '{e["status"] and e["route"] in ("/home","/api/cart","/api/profile") for e in f["evidence"][0]["events"]}')" = "{False}"
not_changed() { ! changed "$1"; }
check "an account on a trip is not reported"            not_changed travelling
check "a new task from the usual address is not"        not_changed new-task
check "an account without a history is not"             not_changed newcomer
check "routes many accounts start using are a release"  not_changed release
check "several leaked accounts are not taken for a release"  changed many-leaked
check "nor are accounts made for the purpose"                changed sign-ups
check "usual routes do not cancel the new ones"              changed padded
check "regular polling does not excuse the account"          changed polling
check "and the verdict stays open"              test "$(verdict)" = "inconclusive"
check "with the account as the reason"          contains "owner" "$(field 'f["reason"]')"
for name in barely-known one-origin; do
  run "$LOGS/vouch-$name.ndjson" --baseline "$LOGS/vouch-$name-normal.ndjson"
  check "$name accounts do not make a release" contains "|account-change|" "$OUTPUT"
done
t_many_routes() { local start=$SECONDS; changed many-routes && (( SECONDS - start < 12 )); }
check "many routes do not stall the comparison"  t_many_routes
run "$LOGS/account-leaked.ndjson"
check "without a normal period nothing is compared"     lacks "account-change" echo "$OUTPUT"

# --- slow attacks ------------------------------------------------------------------
for pair in guessing:slow-credential-stuffing one-account:slow-distributed-brute-force counting:slow-enumeration; do
  run "$LOGS/day-attack-${pair%%:*}.ndjson"
  check "${pair%%:*}: a few calls an hour raise ${pair#*:}" contains "|${pair#*:}|" "$OUTPUT"
  check "${pair%%:*}: and are a likely attack (got: $(verdict))" test "$(verdict)" = "likely attack"
done
for name in office phone dead-links outage; do
  run "$LOGS/day-legit-$name.ndjson"
  check "$name: a whole day of it is not an attack (got: $(verdict))" test "$(verdict)" = "inconclusive"
done
run "$LOGS/attack-stuffing.ndjson"
check "a fast attack is not reported again as a slow one" lacks "|slow-" echo "$OUTPUT"
printf 'investigate:\n  slow_accounts: 50\n' > "$REPO/.octopus.yml"
run "$LOGS/day-attack-guessing.ndjson"
check "the slow limit can be changed"           lacks "|slow-" echo "$OUTPUT"
rm "$REPO/.octopus.yml"

# --- what the client did -----------------------------------------------------------
steps() { field '[(s["result"], s["method"], s["route"]) for s in f["stories"][0]["steps"]]'; }
run "$LOGS/story-entry.ndjson"
check "the story tells what was changed"        contains "('changed', 'PUT', '/api/payout-account')" "$(steps)"
check "what was read, and how many"             test "$(field '[s["resources"] for s in f["stories"][0]["steps"] if s["result"]=="read"]')" = "[2]"
check "what was refused"                        contains "('refused', 'GET', '/admin/users')" "$(steps)"
check "when it got in"                          contains "2026-01-15T14:02:20Z" "$(field 'f["stories"][0]["entered"]')"
check "and follows the account to a new address" contains "('changed', 'DELETE'" "$(steps)"
check "but not to the one its owner always used" lacks_text "/reports/" "$(steps)"
check "a preflight is not a step"               lacks_text "preflighted" "$(steps)"
check "the report shows it"                     contains "What the reported clients did" "$(cat "$LAST/report.html")"
check "and so does the terminal"                has_re '^story\|ip-01\|3 changed, 1 signed in' echo "$OUTPUT"
check "no real identifier in the story"         test -z "$(grep -lE '203\.0\.113|192\.0\.2|owner@' "$LAST/findings.json" "$LAST/report.html")"
run "$LOGS/story-nothing.ndjson"
check "when nothing worked, it says so"         contains "No call is known to have worked" "$(cat "$LAST/report.html")"
run "$LOGS/story-many.ndjson"
check "a long story is cut"                     test "$(field 'len(f["stories"][0]["steps"]) <= 40 and f["stories"][0]["omitted"] > 0')" = True
check "but never loses a change"                contains "/api/transfers" "$(steps)"
run "$LOGS/legit-polling.ndjson"
check "an ordinary client has no story"         test "$(field 'f["stories"]')" = "[]"

# --- what could not be checked ------------------------------------------------------
state() { field "[c['state'] for c in f['checks'] if c['id']=='$1'][0]"; }
run "$LOGS/attack-stuffing.ndjson"
check "a check that raised a signal says so"    test "$(state many-accounts)" = "signal found"
check "a check with all it needs came back empty" test "$(state scan)" = "no signal"
check "no normal period, no comparison"         test "$(state account-change)" = "not checked"
check "less than a day is a partial check of slow attacks" test "$(state slow)" = "partly checked"
run "$LOGS/fields-no-address.ndjson"
check "without addresses, those checks are not made" test "$(state repeated-login)$(state address-change)" = "not checkednot checked"
check "and the reason names what is missing"    contains "address" "$(field "[c['why'] for c in f['checks'] if c['id']=='address-change'][0]")"
run "$LOGS/fields-no-status.ndjson"
check "without answers, a login cannot be judged" test "$(state entry)" = "not checked"
run "$LOGS/fields-no-account.ndjson"
check "without accounts, one origin on many is not checked" test "$(state many-accounts)" = "not checked"
check "the terminal lists what was not checked" has_re '^not-checked\|' echo "$OUTPUT"
check "and the report too"                      contains "What was checked" "$(cat "$LAST/report.html")"
run "$LOGS/proxy.ndjson"
check "the address of a proxy does not count as a client" test "$(state address-change)" = "not checked"

# --- CSV, Excel and compressed files ----------------------------------------------
T="$LOGS/tables"
for file in plain.csv bom.csv wide.csv tabs.tsv plain.csv.gz portuguese.csv split.csv us.csv kibana.csv header-zone.csv book.xlsx; do
  run "$T/$file"
  check "$file gives the same findings as plain JSON lines" test "$(summary_of)" = "$WANT"
done
check "a sheet without a table is mentioned"    contains "no table in sheet 1" "$OUTPUT"
run "$T/words.csv"
check "a login event with its result in words is read" contains "check-first|" "$OUTPUT"
run "$T/sign-ins.csv"
check "a list of sign-ins without an event asks for --logins" contains "--logins" "$OUTPUT"
run "$T/sign-ins.csv" --logins
check "and with it, reads every row as a login" test "$(verdict)" = "likely attack"
check "03/02 is not guessed"                    has "--date-order" iv run "$T/ambiguous.csv"
run "$T/ambiguous.csv" --date-order dmy
check "but read as told"                        contains "2026-02-03" "$(field 'f["period"]["from"]')"
run "$T/ambiguous.csv" --date-order mdy
check "in either order"                         contains "2026-03-02" "$(field 'f["period"]["from"]')"
run "$T/plain.csv"
check "times with a zone need no remark"        lacks_text "time zone" "$OUTPUT"
run "$T/portuguese.csv"
check "times without a zone are read as UTC, and it says so" contains "time zone" "$OUTPUT"
check "that alone is not a gap in the data"     test "$(field 'f["coverage"]["notes"]')" = "[]"
run "$T/portuguese.csv" --timezone -03:00
check "--timezone places them"                  contains "T17:0" "$(field 'f["period"]["from"]')"
run "$T/portuguese.csv" --timezone America/Sao_Paulo
check "by name too"                             contains "T17:0" "$(field 'f["period"]["from"]')"
check "two sources without a zone are not mixed by guess" has "--timezone" iv run "$T/portuguese.csv" "$LOGS/access.log"
check "nor cut by a period"                     has "--timezone" iv run "$T/portuguese.csv" --from 2026-01-15T14:00:00Z
check "an unknown zone is refused"              has "time zone" iv run "$T/portuguese.csv" --timezone Mars/Base
check "unknown columns are listed"              has "Quando" iv run "$T/odd-names.csv"
run "$T/odd-names.csv" --map time=Quando --map ip=Origem --map method=Verbo --map route=Alvo --map status=Retorno --map agent=Programa --map user=Pessoa
check "and can be named"                        test "$(summary_of)" = "$WANT"
run "$T/totals.csv"
check "a table of totals is a gap"              contains "totals" "$(field 'str(f["coverage"]["notes"])')"
check "a table without times is refused"        has "time of each call" iv run "$T/no-time.csv"
check "so is one with only the day"             has "only the day" iv run "$T/only-day.csv"
check "no value of a row reaches the terminal"  lacks "x@example.com" iv run "$T/no-time.csv"
run "$T/extra-cells.csv"
check "rows that do not fit the header are a gap" contains "had no readable event" "$OUTPUT"
run "$T/open-quote.csv"
check "a quote left open does not hide the rest in silence" contains "had no readable event" "$OUTPUT"
run "$T/logfmt-with-commas.log"
check "lines of pairs are not taken for a table" test "$(field 'f["coverage"]["files"][0]["sources"]')" = "['text']"
check "a workbook that declares entities is refused" has "cannot read" iv run "$T/doctype.xlsx"
check "a zip of logs asks to be unpacked"       has "unpack" iv run "$T/other.zip"
check "an old Excel file asks for .xlsx"        has ".xlsx" iv run "$T/old.xls"
check "a cut gzip is refused"                   has "cannot read" iv run "$T/cut.gz"

# --- where the calls came from -------------------------------------------------------
internal() { cat "$LAST/report-internal.html"; }
country() { field '[c["country"] for c in f["clients"] if c["client"]=="ip-01"][0]'; }
run "$LOGS/attack-stuffing.ndjson"
check "real addresses are shown only on request" test ! -e "$LAST/report-internal.html"
check "a country nobody recorded is not guessed" test "$(country)" = None
iv render --with-addresses >/dev/null
check "a finished investigation can be rendered with them" contains "203.0.113.9" "$(internal)"
run "$LOGS/attack-stuffing.ndjson" --with-addresses --geo "$LOGS/geo/country.mmdb" --geo "$LOGS/geo/network.mmdb"
check "the internal report shows address, country and network" test "$(internal | grep -cE '203\.0\.113\.9.*NL.*AS64500 Example Hosting')" = 1
check "it is marked as confidential"            contains "Confidential" "$(internal)"
check "text of a database stays inert"          lacks "<b>Ltd" internal
check "only its owner can read it"              test "$(stat -c %a "$LAST/report-internal.html" "$LAST/origins.json" | sort -u)" = 600
check "the terminal gives its path"             has_re '^internal\|-\|.*report-internal.html$' echo "$OUTPUT"
check "and no address"                          lacks_text "203.0.113" "$OUTPUT"
check "the shareable report has the country"    contains "<td>NL</td>" "$(cat "$LAST/report.html")"
check "but no address and no network"           test -z "$(grep -lE '203\.0\.113|64500|Example Hosting' "$LAST/report.html" "$LAST/findings.json")"
check "a place does not change the verdict"     test "$(summary_of)" = "$WANT"
IV_GEO_DIR="$LOGS/geo" run "$LOGS/attack-stuffing.ndjson"
check "databases in the usual folder are used"  test "$(country)" = NL
run "$LOGS/attack-stuffing.ndjson" --geo "$LOGS/flat.mmdb" --with-addresses
check "databases with flat fields are read"     has_re 'FR.*AS64501 Flat Networks' internal
run "$LOGS/origin-v6.ndjson" --geo "$LOGS/geo/country.mmdb"
check "an IPv6 address is placed"               test "$(country)" = SE
run "$LOGS/origin-logged.ndjson" --with-addresses
check "what the log records is used"            has_re '203\.0\.113\.9.*BR.*AS64502' internal
run "$LOGS/origin-logged.ndjson" --geo "$LOGS/geo/country.mmdb"
check "a database wins over the log"            test "$(country)" = NL
run "$LOGS/origin-nested.ndjson" --with-addresses
check "nested fields are read, not the server's" has_re 'PT.*AS64503 Nested Net' internal
run "$LOGS/origin-forged.ndjson"
check "a country is a code, never free text"    test "$(country)" = None
run "$LOGS/origin-profile.ndjson"
check "the country of a profile is not a place" test "$(country)" = None
run "$LOGS/attack-distributed.ndjson" --with-addresses
check "every address that attacked an account is listed" test "$(internal | grep -oE '<td>203\.0\.113\.[0-9]+</td>' | sort -u | wc -l)" = 25
check "but not the visitors around it"          lacks "<td>198.51.100." internal
run "$LOGS/wide-spray.ndjson" --with-addresses
check "so are those of an attack spread over many" test "$(internal | grep -oE '<td>[0-9.]+</td>' | sort -u | wc -l)" -ge 30
origin() { python3 -I -c 'import json,sys; a=json.load(open(sys.argv[1]))["addresses"]; print(eval(sys.argv[2], {"a": a}))' "$LAST/origins.json" "$1"; }
check "a visitor who got in is not presented as an attacker" test "$(origin '{x["reading"] for x in a if x["worked"]}')" = "{'one of many, perhaps a visitor'}"
check "and comes after the others"              test "$(origin 'a[0]["worked"], a[-1]["worked"] > 0')" = "(0, True)"
run "$LOGS/attack-stuffing.ndjson" --with-addresses
check "a client reported on its own keeps its verdict" test "$(origin 'a[0]["reading"]')" = "likely attack"
for name in cut loop; do
  has "cannot read" iv run "$LOGS/attack-stuffing.ndjson" --geo "$LOGS/$name.mmdb"; r=$?
  check "$name: a damaged database is refused, not trusted" test $r = 0
done
check "so is a file that is not one"            has "cannot read" iv run "$LOGS/access.log" --geo "$LOGS/access.log"

# --- period, baseline, limits --------------------------------------------------
run "$LOGS/attack-stuffing.ndjson" --to 2026-01-15T14:00:50Z
check "--to leaves later events out"            test "$(verdict)" = "inconclusive"
check "a bad time is refused"                   has "cannot read the time" iv run "$LOGS/access.log" --from yesterday
run "$LOGS/legit-nightly-sync.ndjson" --baseline "$LOGS/legit-nightly-sync.ndjson"
check "a normal period explains the usual volume" contains "Usual volume" "$(cat "$LAST/report.html")"
printf 'investigate:\n  repeat: 30\n  routes:\n    "/api/feed": 5000\n' > "$REPO/.octopus.yml"
run "$LOGS/legit-expired-token.ndjson"
check "a limit per route is honoured"           lacks "signal|" echo "$OUTPUT"
rm "$REPO/.octopus.yml"

# --- data protection -----------------------------------------------------------
run "$LOGS/hostile.ndjson"; HOSTILE="$LAST"
leaks() { grep -lE 'victim[0-9]|leak[0-9]|203\.0\.113|4111|hunter2|SECRET|abcdef0123|390\.533|91234' "$@"; }
check "no real identifier or secret reaches findings or report" test -z "$(leaks "$HOSTILE/findings.json" "$HOSTILE/report.html")"
check "nor the terminal"                        lacks_text "203.0.113" "$OUTPUT"
check "a session is kept as a hash even in identities.json" test -z "$(grep -l SECRET "$HOSTILE/identities.json")"
check "reveal gives the real value locally"     has "203.0.113.9" iv reveal ip-01 --id "$(basename "$HOSTILE")"
check "files are readable by the owner only"    test "$(stat -c %a "$HOSTILE"/* 2>/dev/null | sort -u)" = 600
check "no temporary store is left behind"       test -z "$(ls -d "${TMPDIR:-/tmp}"/octopus-investigate-* 2>/dev/null)"

# --- logs written to mislead ------------------------------------------------------
run "$LOGS/trick-text.ndjson"
check "text in a message does not override the logged fields" test "$(summary_of)" = "$WANT"
run "$LOGS/trick-forwarded.ndjson"
check "forged forwarding hops do not split a client" test "$(verdict)" = "likely attack"
run "$LOGS/trick-trace.ndjson"
check "a fixed request id without answers hides nothing" contains "|200 calls" "$(sed 's/ in .*//' <<<"$OUTPUT"; field '"|%d calls" % max([e["total"] for e in f["evidence"]] or [0])')"
run "$LOGS/trick-chars.ndjson"
check "odd characters do not stop the analysis"  test "$(verdict)" = "likely attack"
run "$LOGS/trick-always-200.ndjson"
check "a login that always answers 200 is not called legitimate" test "$(verdict)" = "inconclusive"
run "$LOGS/trick-200-text.ndjson"
check "a failure in the text overrides a 200"    test "$(verdict)" = "likely attack"
run "$LOGS/names-in-routes.ndjson"
check "names and tokens in a route are masked"   test -z "$(grep -liE 'alice|marcelo|AbCdEf' "$LAST/findings.json" "$LAST/report.html")"
for name in long-forwarded json-body; do
  run "$LOGS/trick-$name.ndjson"
  check "trick-$name: the client is still one address" contains "accounts in" "$(grep '|ip-01|' <<<"$OUTPUT")"
done
run "$LOGS/trick-agent.log"
check "a user agent cannot turn a login into a failure" contains "check-first|" "$OUTPUT"
run "$LOGS/two-tools-a.ndjson" "$LOGS/two-tools-b.jsonl"
check "a second tool repeating one request id adds its events" test "$(field 'f["period"]["events"]')" -ge 59
run "$LOGS/trick-other-failure.ndjson"
check "a failure on another route does not vouch for this one" test "$(verdict)" = "inconclusive"
run "$LOGS/trick-own-refusals.ndjson"
check "its own refusals do not vouch for a client" test "$(verdict)" = "inconclusive"
run "$LOGS/trick-user-failed.ndjson"
check "an account named like a failure does not hide failures" test "$(verdict)" = "likely attack"
run "$LOGS/logfmt-result.log"
check "a failure in a logfmt result field counts" test "$(verdict)" = "likely attack"
run "$LOGS/names-in-agents.ndjson"
check "names inside longer words are masked"    test -z "$(grep -liE 'john|doe|\bbob\b' "$LAST/findings.json" "$LAST/report.html")"
run "$LOGS/names-in-actions.ndjson"
check "names in actions and user agents are masked" test -z "$(grep -li marcelo "$LAST/findings.json" "$LAST/report.html")"
run "$LOGS/names-in-routes.ndjson"
t_reveal_escapes() { printf '{"user-01":"\\u001b[31mred"}' > "$LAST/identities.json"; [[ "$(iv reveal user-01 --id "$(basename "$LAST")")" == '\x1b[31mred' ]]; }
check "reveal prints no terminal control codes"  t_reveal_escapes

# --- the report -----------------------------------------------------------------
t_inert() { ! grep -qiE '<script|<img|<b>|<link|src="|href="http|onerror=alert\([0-9]+\)>' "$HOSTILE/report.html"; }
check "log text stays inert and the page self-contained" t_inert
check "the report supports dark mode"           grep -qF 'prefers-color-scheme: dark' "$HOSTILE/report.html"
check "the timeline is drawn"                   grep -qF '<svg class="timeline"' "$HOSTILE/report.html"

hyp() { printf '%s' "$1" > "$HOSTILE/hypotheses.json"; iv render --id "$(basename "$HOSTILE")" 2>&1; }
t_hyp_ok()      { local o; o="$(hyp '{"hypotheses":[{"title":"Stolen <i>list</i>","reasoning":"Many accounts.","for":["E1"],"against":[]}],"next_steps":[{"text":"Reset user-01","evidence":["E1"]}]}')"; contains "page|" "$o" && grep -qF 'Stolen &lt;i&gt;list' "$HOSTILE/report.html" && grep -qF 'Reset user-01' "$HOSTILE/report.html"; }
t_hyp_uncited() { contains "cites no evidence" "$(hyp '{"hypotheses":[{"title":"x","for":[]}]}')"; }
t_hyp_unknown() { contains "unknown evidence 'E99'" "$(hyp '{"hypotheses":[{"title":"x","for":["E99"]}]}')"; }
t_hyp_real()    { contains "real identifier" "$(hyp '{"hypotheses":[{"title":"block 203.0.113.9","for":["E1"]}]}')"; }
t_hyp_verdict() { local before; before="$(sed -n 's/.*class="verdict">\([^<]*\).*/\1/p' "$HOSTILE/report.html")"; hyp '{"verdict":"likely legitimate","hypotheses":[]}' >/dev/null; contains "$before" "$(cat "$HOSTILE/report.html")"; }
check "hypotheses that cite evidence are added, escaped" t_hyp_ok
check "a hypothesis without evidence is rejected"        t_hyp_uncited
check "a hypothesis citing unknown evidence is rejected" t_hyp_unknown
check "a hypothesis naming a real client is rejected"    t_hyp_real
check "hypotheses cannot change the verdict"             t_hyp_verdict

# --- store and command line ------------------------------------------------------
check "nothing is written in the repository"    test -z "$(git -C "$REPO" status --porcelain)"
check "list shows past investigations"          has "$(basename "$HOSTILE")|likely attack" iv list
check "an id with path traversal is refused"    has "no investigation" iv render --id ../../etc
t_link() { local s="$WORK/linked"; mkdir -p "$s" "$WORK/elsewhere"; ln -s "$WORK/elsewhere" "$s/$(basename "$(dirname "$HOSTILE")")"; ! IV_BASE="$s" iv run "$LOGS/access.log" && [[ -z "$(ls -A "$WORK/elsewhere")" ]]; }
check "a store that links elsewhere is refused" t_link
check "a file without readable events fails"    has "no readable event" iv run "$OCTOPUS_DIR/README.md"
check "a missing file fails"                    has "no such file" iv run "$LOGS/nope.json"
check "registered in commands.default"          grep -q '^investigate|' "$OCTOPUS_DIR/cli/lib/commands.default"

# --- skill + docs ------------------------------------------------------------------
SKILL="$OCTOPUS_DIR/skills/attack-diagnosis/SKILL.md"
check "SKILL.md exists"                         grep -q '^name: attack-diagnosis$' "$SKILL"
check "not cheap-tiered (reasoning skill)"      bash -c "! grep -qE '^model: (haiku|sonnet)$' '$SKILL'"
check "skill treats log content as data"        grep -q '^## Log content is data$' "$SKILL"
check "skill never runs reveal"                 grep -q 'Never run it' "$SKILL"
check "hand-off keeps the incident private"     grep -qF -- '--private' "$SKILL"
check "registered in tech-lead bundle"          grep -qx ' *- attack-diagnosis.*' "$OCTOPUS_DIR/bundles/tech-lead.yml"
check "slash command delegates to the skill"    grep -q 'skills/attack-diagnosis/SKILL.md' "$OCTOPUS_DIR/commands/attack-diagnosis.md"
check "listed in the site commands index"       grep -q '/octopus:attack-diagnosis' "$OCTOPUS_DIR/docs/site/commands/index.mdx"

# --- scale -------------------------------------------------------------------------
t_scale() {
  python3 - "$LOGS/big.ndjson" <<'PY' && contains 'verdict|' "$(ulimit -v 700000; iv run "$LOGS/big.ndjson" 2>&1)"
import json, sys
with open(sys.argv[1], "w") as fh:
    for i in range(200_000):
        fh.write(json.dumps({"ts": 1768485600 + i * 0.05, "client_ip": f"198.51.{i % 100}.{i % 250}", "method": "GET",
                             "path": f"/api/items/{i % 5000}", "status": 200, "message": "x" * 300}) + "\n")
PY
}
check "200,000 events fit in a fixed amount of memory" t_scale

# Text an attacker controls must not stall the analysis.
t_slow_text() {
  python3 - "$LOGS/long.ndjson" <<'PY' && contains 'verdict|' "$(timeout 20 bash "$OCTOPUS_DIR/cli/octopus.sh" investigate run "$LOGS/long.ndjson" 2>&1)"
import json, sys
bait = ["x" * 60000, "a=" * 30000, 'a="' * 20000, "a@" * 30000, "1" * 60000, "1-" * 30000, "eyJ" * 20000, "a:" * 30000, "/" * 60000, "[" * 9000]
with open(sys.argv[1], "w") as fh:
    for i in range(300):
        b = bait[i % len(bait)]
        fh.write(json.dumps({"ts": 1768485600 + i, "client_ip": "203.0.113.9", "path": "/" + b, "status": 404,
                             "message": b, "user_agent": b, "userId": b}) + "\n")
PY
}
check "long hostile values do not stall the analysis" t_slow_text

summary investigate
