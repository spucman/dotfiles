package app

data class Account(
    val id: String,
    val balanceCents: Long,
)

data class LedgerEntry(
    val fromId: String,
    val toId: String,
    val cents: Long,
)

data class AuditRecord(
    val action: String,
    val subjectId: String,
)
