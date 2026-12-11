package app

import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.transaction.PlatformTransactionManager
import org.springframework.transaction.TransactionDefinition
import org.springframework.transaction.TransactionStatus
import org.springframework.transaction.annotation.EnableTransactionManagement
import org.springframework.transaction.support.SimpleTransactionStatus

@Configuration
@EnableTransactionManagement
class TransactionConfig {

    @Bean
    fun transactionManager(): PlatformTransactionManager = LocalTransactionManager()
}

class LocalTransactionManager : PlatformTransactionManager {

    override fun getTransaction(definition: TransactionDefinition?): TransactionStatus = SimpleTransactionStatus()

    override fun commit(status: TransactionStatus) {
        // all repositories in this module are in-memory: nothing to flush
    }

    override fun rollback(status: TransactionStatus) {
        // all repositories in this module are in-memory: nothing to undo
    }
}
