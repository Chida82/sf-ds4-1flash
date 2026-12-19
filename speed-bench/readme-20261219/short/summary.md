floor 42.9 C, target 44.9 C, runs 3

| Metric | ds4 | sf | vs ds4 |
|---|---:|---:|---:|
| ttft 512 | 7.0 | 8.2 | -14.5% |
| first token 512 ms | 688.9 | 109.7 | +528.3% |
| append +512 at 512 | 19.1 | 3.4 | +453.9% |
| first token 1024 ms | 36.8 | 104.4 | -64.7% |
| append +512 at 1024 | 18.5 | 3.3 | +459.5% |
| first token 1536 ms | 35.8 | 103.5 | -65.4% |

Spread (max-min)/median per column, worst metric:
- ds4: 13.7% (first token 512 ms)
- sf: 21.7% (first token 1536 ms)
