export interface Db {
  run(sql: string, params?: unknown[]): void;
  transaction<T>(fn: () => T): () => T;
}
