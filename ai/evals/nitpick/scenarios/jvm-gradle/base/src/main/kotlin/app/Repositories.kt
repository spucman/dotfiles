package app

interface AccountRepository {
    fun save(account: Account)
}

interface LedgerRepository {
    fun append(entry: LedgerEntry)
}

interface AuditRepository {
    fun save(record: AuditRecord)
}
