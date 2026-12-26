floor 39.0 C, target 41.0 C, runs 3

| Metric | ds4 | sf | vs ds4 |
|---|---:|---:|---:|
| ttft 512 | 7.3 | 6.6 | +10.7% |
| first token 512 ms | 557.6 | 129.7 | +329.8% |
| append +512 at 512 | 19.1 | 3.1 | +515.0% |
| first token 1024 ms | 37.9 | 103.0 | -63.2% |
| append +512 at 1024 | 18.4 | 3.0 | +510.3% |
| first token 1536 ms | 35.7 | 91.3 | -60.9% |

Spread (max-min)/median per column, worst metric:
- ds4: 14.2% (first token 512 ms)
- sf: 35.2% (first token 512 ms)
