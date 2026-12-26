# Security-Scan Patterns (default)

> Embedded default. Override at `docs/audit-security/patterns.md`.
> Overrides append; they do not replace the defaults.

## Path tokens

auth, jwt, oauth, secret, token, password, credential, permission, role,
middleware, .env, login, signup, session, cookie

## Content regex

- `\bsk-\w+`
- `ghp_[A-Za-z0-9]+`
- `Bearer\s+[A-Za-z0-9._-]+`
- `api_key\s*=|apikey\s*=|API_KEY\s*=`
- `password\s*=|PASSWORD\s*=|passwd\s*=`
- `secret\s*=|SECRET\s*=|private_key`
- `dangerouslySkipPermissions|--no-verify`
- `(SELECT|select)\s.*\s(FROM|from)\s.*(["']\s*[+.%]|\$?\{[A-Za-z_])`
- `((INSERT|insert)\s+(INTO|into)|(DELETE|delete)\s+(FROM|from))\s.*(["']\s*[+.%]|\$?\{[A-Za-z_])`
- `(UPDATE|update)\s.*\s(SET|set)\s.*(["']\s*[+.%]|\$?\{[A-Za-z_])`
- `\b(exec|execSync|system|popen|shell_exec)\s*\(.*(["']\s*[+.%]|\$?\{[A-Za-z_])`
- `shell\s*=\s*True|\beval\s*\(|new Function\s*\(`
- `dangerouslySetInnerHTML|innerHTML\s*=`
