#!/bin/bash
# Turn on sign-in email (Resend). BJ runs this himself, once, after verifying yachtpedigree.com at resend.com.
#   infra/envs/live/email_setup.sh
# 1. asks for the Resend API key (hidden typing; never printed, never in git)
# 2. sends one test email to the address you give, so we know the key and domain work
# 3. writes NALA_EMAIL_PROVIDER / NALA_EMAIL_KEY / NALA_EMAIL_FROM into .env.live (git-ignored)
# Then: infra/envs/live/up.sh passes them to the app and sign-in opens.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mutate_guard "$@"   # SOP: backup before and after
FROM='Pedigreed Yacht Guide <signin@yachtpedigree.com>'

read -r -s -p "Resend API key (starts with re_; typing is hidden): " KEY; echo
case "$KEY" in re_*) ;; *) die "that doesn't look like a Resend key (should start with re_)";; esac
read -r -p "Send a test email to: " TO
[[ "$TO" == *@*.* ]] || die "not an email address"

BODY=$(python3 -c 'import json,sys; print(json.dumps({"from":sys.argv[1],"to":[sys.argv[2]],"subject":"Nala email test","text":"If you can read this, sign-in email works."}))' "$FROM" "$TO")
CODE=$(curl -s -o /tmp/nala_resend_test.$$ -w '%{http_code}' https://api.resend.com/emails \
  -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' -d "$BODY")
if [ "$CODE" != 200 ]; then
  echo "Resend said $CODE: $(head -c 300 /tmp/nala_resend_test.$$)"; rm -f /tmp/nala_resend_test.$$
  die "test email failed. Most likely the domain isn't verified yet at resend.com/domains. Nothing was saved."
fi
rm -f /tmp/nala_resend_test.$$
echo "Test email sent to $TO. Check the inbox (and spam)."

# replace any old values, then append the new ones
( umask 077
  grep -v -E '^(NALA_EMAIL_PROVIDER|NALA_EMAIL_KEY|NALA_EMAIL_FROM)=' "$ENVF" > "$ENVF.tmp" || true
  { echo "# Sign-in email (email_setup.sh, $(date))"
    echo "NALA_EMAIL_PROVIDER=resend"
    echo "NALA_EMAIL_KEY=$KEY"
    echo "NALA_EMAIL_FROM=\"$FROM\""; } >> "$ENVF.tmp"
  mv "$ENVF.tmp" "$ENVF" )
echo "Saved to .env.live. Next: infra/envs/live/up.sh (turns sign-in on for the live site)."
