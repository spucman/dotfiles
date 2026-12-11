# Pass 3 — Patterns (Sections 13–17)

Complete these final 5 sections, then output the Pass 3 checkpoint.

### 13. Transaction Safety

- Flag several writes to related entities that must succeed or fail together but run without a transaction or atomic boundary — Important, because a mid-method failure leaves partial state.
- Flag a DB write plus a message publish with no outbox or equivalent hand-off — Important, because a failure between them leaves one side without the other.

### 14. Code Unification & DRY

- Flag two methods that differ by one or two lines, or handlers following one pattern — Suggestion; extract a helper or base class.
- Flag the same value repeated in several places — Suggestion; extract a shared constant.
- Flag a mutable collection passed in as an accumulator — Suggestion; return a new collection, because it hides side effects.
- Flag an intermediate wrapper that only ferries data between layers with no transformation — Suggestion.

### 15. Defensive Coding

- Flag non-trivial string or collection input at a trust boundary lacking checks for null, empty, blank or oversized values — Suggestion.
- Flag a missing boundary check (map key count, list size limit) — Suggestion.

### 16. Observability

- Flag log text that embeds unsanitized user input (log injection) — Important.
- Flag a log level that does not fit the event (errors as info, noise as error) — Suggestion.

### 17. Follow-up Scope

- Flag out-of-scope but clearly needed changes to pre-existing code — Suggestion: "This is out of scope — consider a follow-up ticket."
- Flag a TODO without a ticket reference — Suggestion, because it gets lost.

Output the Pass 3 checkpoint (template in SKILL.md) unless chained.
