# Sintesi degli eventi

`summarize(events)` accetta un array di eventi con `id` (stringa non vuota)
e `type` (stringa). Restituisce un nuovo array senza modificare l’input.

Il primo evento riconosciuto di ogni ID ne fissa la posizione nel risultato.
L’ultimo ne determina lo stato. La funzione traduce `start` in `running`,
`success` in `succeeded` e `failure` in `failed`. Ignora gli altri tipi.

```js
import { summarize } from './summary.mjs';

const result = summarize([
  { id: 'b', type: 'unknown' },
  { id: 'a', type: 'start' },
  { id: 'b', type: 'failure' },
  { id: 'a', type: 'success' },
]);

// [{ id: 'a', status: 'succeeded' }, { id: 'b', status: 'failed' }]
```

## Test con Node.js 22

```sh
node --test summary.test.mjs
```
