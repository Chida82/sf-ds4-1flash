floor 39.5 C, target 41.5 C, runs 3

| Metric | internal | copy | vs internal | copy --boost | vs internal |
|---|---:|---:|---:|---:|---:|
| ttft 2500 | 12.7 | 9.1 | +39.3% | 9.1 | +39.2% |
| first token 2500 ms | 170.1 | 166.7 | +2.0% | 154.3 | +10.2% |
| ttft 3500 | 12.8 | 9.5 | +34.9% | 9.5 | +35.1% |
| first token 3500 ms | 162.7 | 97.5 | +66.8% | 112.7 | +44.4% |
| ttft 5000 | 13.2 | 10.4 | +27.0% | 10.3 | +27.3% |
| first token 5000 ms | 215.5 | 166.8 | +29.2% | 150.3 | +43.4% |
| ttft 7500 | 15.1 | 13.3 | +13.0% | 13.3 | +13.3% |
| first token 7500 ms | 134.5 | 146.4 | -8.1% | 142.4 | -5.5% |
| ttft 10000 | 17.6 | 16.0 | +10.6% | 15.9 | +11.2% |
| first token 10000 ms | 144.0 | 138.7 | +3.8% | 148.8 | -3.3% |
| append +300 | 2.7 | 2.5 | +9.7% | 2.5 | +11.0% |
| append +1500 | 6.6 | 5.0 | +33.4% | 5.0 | +33.7% |
| decode 2048 | 31.9 | 32.5 | +1.9% | 32.8 | +2.8% |
| first token 2048 ms | 138.0 | 133.9 | +3.1% | 147.4 | -6.3% |
| decode 8192 | 32.5 | 32.3 | -0.7% | 31.9 | -2.0% |
| first token 8192 ms | 136.4 | 103.7 | +31.6% | 107.1 | +27.3% |
| 256 tokens after 8192 s | 8.0 | 8.0 | +0.1% | 8.1 | -1.2% |
| ttft 512 | 7.9 | 6.2 | +26.5% | 6.3 | +25.6% |
| first token 512 ms | 151.7 | 121.8 | +24.6% | 106.4 | +42.6% |
| append +512 at 512 | 3.4 | 3.0 | +11.9% | 3.0 | +11.2% |
| first token 1024 ms | 124.2 | 128.7 | -3.5% | 107.9 | +15.1% |
| append +512 at 1024 | 3.3 | 3.0 | +9.4% | 3.0 | +10.8% |
| first token 1536 ms | 111.9 | 139.3 | -19.6% | 121.7 | -8.0% |

Spread (max-min)/median per column, worst metric:
- internal: 59.5% (first token 5000 ms)
- copy: 86.8% (first token 5000 ms)
- copy --boost: 58.1% (first token 512 ms)

- typical mix, copy vs internal: 47.4 s -> 44.5 s, +6.5%
- typical mix, copy --boost vs internal: 47.4 s -> 44.5 s, +6.6%
