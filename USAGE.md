# Sintesi degli eventi

`summarize(events)` accetta un array di oggetti con `id` (stringa non vuota)
e `type` (stringa). Lascia invariati l'array e i suoi oggetti.

| Evento | Stato |
| --- | --- |
| `start` | `running` |
| `success` | `succeeded` |
| `failure` | `failed` |

La funzione ignora gli altri tipi. Restituisce un array con un oggetto
`{ id, status }` per ogni ID riconosciuto. Il primo evento riconosciuto
per quell'ID ne determina la posizione, l'ultimo ne determina lo stato.

```js
import { summarize } from './summary.mjs';

const result = summarize([
  { id: 'b', type: 'unknown' },
  { id: 'a', type: 'start' },
  { id: 'b', type: 'failure' },
  { id: 'a', type: 'success' },
]);

// [{ id: 'a', status: 'succeeded' }, { id: 'b', status: 'failed' }]
console.log(result);
```

Per eseguire i test con Node.js 22 dalla radice del progetto, usa

```sh
node --test summary.test.mjs
```
