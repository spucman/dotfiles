package app

import org.springframework.stereotype.Service
import org.springframework.transaction.annotation.Transactional

@Service
class SettlementService(
    private val accounts: AccountRepository,
    private val ledger: LedgerRepository,
    private val audit: AuditRepository,
) {

    @Transactional
    fun settle(
        from: Account,
        to: Account,
        cents: Long,
    ) {
        accounts.save(from.copy(balanceCents = from.balanceCents - cents))
        accounts.save(to.copy(balanceCents = to.balanceCents + cents))
        ledger.append(LedgerEntry(from.id, to.id, cents))
        audit.save(AuditRecord("settlement", from.id))
    }
}
