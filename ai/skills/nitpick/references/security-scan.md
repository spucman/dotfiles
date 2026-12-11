# Security Scan (scope item: security)

Read this file when scope item `security` runs (see the Scope section of SKILL.md). Scan changed and new files against S1–S6, validating at trust boundaries only (trusted internal code needs no re-check), then report using the Output block below. Critical findings go through PROVE: a Critical security finding stands only if it is PROVEN.

## Severity Mapping

| Old security severity | Severity in this skill | Notes |
|---|---|---|
| Critical | Critical | Needs PROVEN |
| High | Important | |
| Medium | Important | |
| Low | Suggestion | |

Old scale: Critical = secrets, SQL injection, auth bypass. High = missing auth, XSS. Medium = no rate limit, weak hashing. Low = missing headers.

---

### S1. Secrets Detection
Look for:
- Hardcoded passwords, API keys, tokens, certificates
- Cloud keys (AWS, GCP, Azure), connection strings with credentials
- Private keys (RSA, SSH, PGP)
- `.env` files committed to version control
- Base64-encoded secrets

**Patterns to search:**
```
password\s*=\s*['"][^'"]+['"]
api[_-]?key\s*=\s*['"][^'"]+['"]
(secret|token|credential)\s*[:=]\s*['"][^'"]+['"]
-----BEGIN (RSA |EC |)PRIVATE KEY-----
AKIA[A-Z0-9]{16}
ghp_[a-zA-Z0-9]{36}
```

### S2. Injection Vulnerabilities
- SQL injection (string concatenation in queries, unsanitized inputs)
- XSS (unescaped user content in HTML output)
- Command injection (shell exec with user input)
- Path traversal (user input in file paths without sanitization)
- Template injection (user input in template strings)
- LDAP injection, XML injection, header injection
- Flag SSRF when a request URL is user-controlled and not allowlisted — Important, because it reaches internal services
- Flag deserialization when untrusted input reaches `pickle`, `ObjectInputStream` or `yaml.load` — Important, because it runs code
- Flag an open redirect when the target is an unchecked request parameter — Important, because it enables phishing
- Flag an upload when type, size or path is unvalidated — Important, because it allows overwrites or code execution
- Flag mass assignment when request bodies bind straight to entities — Important, because clients set protected fields
- Flag prompt injection when untrusted text reaches an LLM prompt with shell or tool access — Important, because outsiders trigger actions

### S3. Authentication & Authorization
- Missing authentication on endpoints that need it
- Missing authorization checks (role/permission verification)
- Insecure session management
- Weak password policies
- Missing CSRF protection
- JWT issues (no expiry, weak algorithm, algorithm confusion)
- Flag CORS or cookies when `*` origin meets credentials, or a session cookie lacks `HttpOnly`/`Secure`/`SameSite` — Important, because other sites can use the session
- Flag crypto misuse (MD5/SHA-1 passwords, ECB, static IV, `Math.random` tokens) — Important, because secrets become guessable

### S4. Data Exposure
- Sensitive data in logs (PII, credentials, tokens)
- Overly verbose error messages exposing internals
- Missing data encryption at rest or in transit
- Sensitive data in URL parameters (logged in access logs)
- Missing PII handling compliance patterns

### S5. Dependency Security
Run available audit tools:
- `npm audit` / `yarn audit` / `pnpm audit` for Node.js
- `pip audit` / `safety check` for Python
- `trivy` or `grype` for container images and filesystems
- Check for known CVEs in dependency versions
- Flag a new dependency with a typosquat-like name, install scripts or native modules — Important, because it runs third-party code at install; install scripts cannot be checked without network, so mark them unverified

### S6. Infrastructure Security
- Containers running as root
- Missing resource limits in K8s manifests
- Overly permissive RBAC rules
- Exposed ports that shouldn't be public
- Missing network policies
- Insecure TLS configuration

---

## Output

When `standard` is not in scope, emit only this block and no code verdict.

```
### Security Scan

#### Summary
[Overall security posture assessment]
Scan scope: [files/directories scanned]

#### Critical Findings
- **[VULN-001] [Title]** [PROVEN | PROVEN (static)] (`file:line`)
  - Type: [Injection / Secrets / Auth / etc.]
  - Risk: [What could go wrong]
  - Evidence: [Code snippet or pattern found]
(UNPROVEN candidates: list under `#### Needs human review (unproven)` as `Critical candidate` + the call that would prove it.)

#### Important Findings
[Same entry format as Critical]

#### Suggestions
[Same entry format as Critical]

#### Dependency Audit
- [Tool used]: [summary of findings]

**Security:** PASS | PASS (n unverified Critical candidates) | FAIL
```

`Security: FAIL` means at least one PROVEN Critical security finding. Otherwise `Security: PASS`, even when Important findings or Suggestions are listed. When Critical security candidates remain UNPROVEN, write `Security: PASS (n unverified Critical candidates)` instead of a bare PASS.
