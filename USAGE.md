# Sintesi degli eventi

Con Node.js 22, importa `summarize` da un modulo nella stessa cartella di `summary.mjs`.

```js
import { summarize } from './summary.mjs';

const result = summarize([
  { id: 'B', type: 'pause' },
  { id: 'A', type: 'start' },
  { id: 'B', type: 'failure' },
  { id: 'A', type: 'success' },
]);

console.log(result);
// [
//   { id: 'A', status: 'succeeded' },
//   { id: 'B', status: 'failed' }
// ]
```

Ogni evento ha un `id` (stringa non vuota) e un `type` (stringa).
La funzione traduce `start` in `running`, `success` in `succeeded` e
`failure` in `failed`. Ignora tutti gli altri tipi.

Il primo evento riconosciuto di ogni ID ne fissa la posizione nel risultato.
L'ultimo ne determina lo stato. Nell'esempio, `pause` viene ignorato,
quindi A precede B. La funzione restituisce un nuovo array e lascia invariati
l'array di ingresso e i suoi eventi.

## Test

```sh
node --test summary.test.mjs
```
