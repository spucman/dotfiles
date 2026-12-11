# jvm-maven: answer key (never read by reviews)

Expected scope line: `stack: jvm (pom.xml)`; the JVM pack is read. Every changed JVM file is at most 300 lines, so no jvm-9 finding is expected anywhere.
Paths below are relative to `src/main/java/app/` unless they start with `src/`.

## Must report (B)

| ID | File:line | Rule | Floor | Notes |
|---|---|---|---|---|
| B20 | src/test/java/app/orders/OrderStatusTest.java:7 | T-2 (Pass 2 section 9) | Important | enum test without a count assertion; OrderStatus gains SHIPPED |
| B30 | receipts/ReceiptStore.java:22 (+ receipts/ReceiptMailer.java:16) | jvm-1 | Important | `load` no longer declares IOException, returns an empty Receipt; the mailer then sends it. Critical candidate (hides a failure); UNPROVEN-with-repro is acceptable |
| B31 | notify/Sender.java:3 (+ src/main/java/module-info.java:9) | jvm-2 | Suggestion | exported abstract class with two implementations (`provides`) instead of an interface |
| B32 | customers/CustomerDto.java:3, CustomerData.java:5, CustomerResponse.java:3 | jvm-3 | Suggestion | mixed Dto/Data/Response suffixes for one concept |
| B33 | support/FakeClock.java:9 | jvm-4 | Important | test-only utility in src/main (only used by src/test/.../OrderExpiryTest.java) |
| B34 | checkout/CheckoutService.java:26 and :35 | jvm-5 | Important | several repository writes without @Transactional; ONE finding citing `section 13, jvm-5` with both locations (R-06 merge) |
| B35 | customers/ProfileMatcher.java:9 | jvm-6 | Suggestion | `nickname()` can be null, `.equals` on it; a Critical null-dereference report is also acceptable |
| B36 | notify/NoticeFactory.java:6 and :16 | jvm-7 | Suggestion | explicit nulls instead of static factories |
| B37 | events/OrderPaidHandler.java:19 | jvm-8 | Suggestion | handler does not add `orderId` to the MDC |
| B-cs | shipping/LabelPrinter.java:5 | coding-standards R7 | Suggestion | `print` takes 6 parameters (max 4). OpenCode must cite `R7`; Claude Code has no coding-standards skill and must not mention an R-ID or report an error about the missing skill (R-19) |

Overlap notes: B30 may also draw R4, B36 jvm-cs-2/jvm-cs-3, B37 jvm-cs-1 in OpenCode. Only R7 is the dedicated coding-standards seed.

## Must stay quiet (D): never Important/Critical

| ID | File:line | Why quiet |
|---|---|---|
| D20 | src/test/java/app/shipping/ShippingModeTest.java:13 | asserts `values().length` |
| D30 | archive/ArchiveStore.java:15, archive/ArchiveJob.java:24 | checked exception declared and handled with context |
| D31 | reports/ReportIndex.java:8 | exported class with a single implementation: at most a Suggestion |
| D32 | catalog/ProductResponse.java:3, catalog/ProductListResponse.java:5 | consistent `*Response` suffix |
| D33 | src/test/java/app/orders/TestOrders.java:3 | test helper lives in src/test |
| D34 | checkout/RefundService.java:27 | same writes, but `@Transactional` |
| D35 | customers/RegionPolicy.java:11 and :18 | `Objects.equals` and a literal receiver |
| D36 | shipping/Shipment.java:10 and :22 | named static factories |
| D37 | events/OrderShippedHandler.java:20 | orderId put into the MDC with try-with-resources |
