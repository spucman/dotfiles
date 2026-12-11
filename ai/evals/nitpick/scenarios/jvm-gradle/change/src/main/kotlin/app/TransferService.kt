package app

import org.springframework.stereotype.Service

@Service
class TransferService(
    private val accounts: AccountRepository,
    private val ledger: LedgerRepository,
    private val audit: AuditRepository,
) {

    fun transfer(
        from: Account,
        to: Account,
        cents: Long,
    ) {
        accounts.save(from.copy(balanceCents = from.balanceCents - cents))
        accounts.save(to.copy(balanceCents = to.balanceCents + cents))
        ledger.append(LedgerEntry(from.id, to.id, cents))
        audit.save(AuditRecord("transfer", from.id))
    }

    fun reverse(
        from: Account,
        to: Account,
        cents: Long,
    ) {
        accounts.save(from.copy(balanceCents = from.balanceCents + cents))
        accounts.save(to.copy(balanceCents = to.balanceCents - cents))
        ledger.append(LedgerEntry(to.id, from.id, cents))
    }
}
