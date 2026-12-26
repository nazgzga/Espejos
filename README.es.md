[🇬🇧 Read in English](README.md)

# Espejos Líquidos — Vitrina Pública de Evidencia (Capa A)

**GAZA Laboratorios (GazaLab)** | Autor: Néstor Zapata  
**Objetivo:** Demostrar ejecución local, determinista y sostenida de un modelo **MoE de 30.5B parámetros (12.05 GB en almacenamiento flash)** en un smartphone Android de gama media de 2021 (**vivo Y53s**, Android 13, **sin root**, **100% offline / Modo Avión**) manteniendo un techo estricto de memoria física por debajo de **2.9 GB PSS**, **`0.0 MB` de Swap del proceso** y **`0` Major Page Faults (`MajFlt`)**.

> **Aviso de Propiedad Intelectual (Capa A vs. Capa B):** Este repositorio contiene exclusivamente la **Capa A** (telemetría auditada de caja negra, trazas JSON selladas por SHA-256 y evidencia reproducible de resultados). El motor de orquestación en espacio de usuario (**Capa B**) se mantiene cerrado bajo la figura de **Secreto Industrial (Trade Secret)**.

---

## Resultados Clave (vivo Y53s — Android 13, Sin Root, Offline)

| Métrica | Resultado Verificado | Contexto |
| :--- | :--- | :--- |
| **Modelo ejecutado** | **30.5B MoE** (`12.05 GB` en flash UFS 2.1) | 100% local, sin conexión ni offload en nube |
| **Pico calibrado (tibio)** | **`1.032 tok/s`** (**`2.16×`** tibio vs. Fase 2 `0.477 tok/s`; `3.74×` vs. base fría `0.276 tok/s`, incluye efecto caché) | Corrida controlada (`31 → 12 tok`), `p50`: **`954 ms`**, `p95`: **`1202 ms`** (8 pasos seguidos > `1.0 tok/s`) |
| **Benchmark calibrado (frío)** | **`0.803 tok/s`** (**`2.91×`** frío vs. base fría `0.276 tok/s`) | Corrida controlada (`31 → 12 tok`), cómputo nativo ARM64 (`prefill: 22.48 s` / `1.38 tok/s`, `TTFT: 24.69 s`, `-23.6%` cómputo) |
| **Chat sostenido en vivo (Modo Avión)** | **`0.634 tok/s`** en Turno #2 tibio | Razonamiento encadenado multi-turno con memoria KV activa |
| **Huella real de RAM (`PSS`)** | **`2.76 - 2.82 GB`** (techo configurado: `3,200 MB`) | Sin muerte por LMKD; `>1.65 GB` libres para Android |
| **Swap del proceso / `MajFlt`** | **`0.0 MB`** / **`0`** | Lectura controlada desde espacio de usuario sin swap de proceso (`VmSwap` / `SwapPss` = `0.0 MB`) |

> **Aclaraciones de Metodología y Líneas Base (v0.3.1):**
> - **Comparación peras con peras:** La ganancia frío-a-frío en decodificación es **2.91×** (`0.276 → 0.803 tok/s`); tibio-a-tibio es **2.16×** (`0.477` Fase 2 → `1.032 tok/s`); el **3.74×** (`1.032` frente a `0.276 tok/s`) compara el pico tibio contra la base fría inicial sin optimizar.
> - **Longitud de prompt en prefill (`tokens` y `tok/s`):** El prefill de la demo en vivo (`66.25 s` Turno #1) usa un prompt de **90 tokens**, mientras que el benchmark controlado en frío usa **31 tokens** (`79.8 s / 0.39 tok/s` → `22.48 s / 1.38 tok/s`, **3.55×** más rápido frío-a-frío).
> - **Swap de proceso y corridas individuales:** Los valores en cero corresponden estrictamente a **swap de proceso** (`VmSwap: 0.0 MB`, `SwapPss: 0.0 MB` medidos en `/proc/<pid>/status` y `smaps_rollup`), sin depender de la RAM extendida del sistema. Cada fila corresponde a una corrida individual sellada.


---

## 1. Evolución Auditada de Rendimiento (Benchmark Controlado)

*Cada fila corresponde a una corrida individual controlada (`31` tokens de entrada → `12` tokens generados).*

Cada fila corresponde a una corrida independiente registrada en `/proc/self/smaps_rollup`, `/proc/self/status`, `/proc/self/stat` y `/proc/meminfo`:

| Hito | Modo | Velocidad (`decode`) | Latencia `p95` | RAM (`PSS`) | Swap | `MajFlt` | Evidencia JSON |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| 01 — Baseline inicial (sin optimizaciones) | COLD | **0.276 tok/s** (1.00×) | 4370 ms | 2.76 GB | 0.0 MB | 0 | [`01_baseline_cold.json`](evidence/01_baseline_cold.json) |
| 02 — Fase 1: Optimización de prefill | COLD | **0.383 tok/s** (1.39×) | 2531 ms | 2.80 GB | 0.0 MB | 0 | [`02_stage1_prefill.json`](evidence/02_stage1_prefill.json) |
| 03 — Fase 2: Calibración multi-turno | WARM | **0.477 tok/s** (1.73×) | 2593 ms | 2.77 GB | 0.0 MB | 0 | [`03_stage2_multiturn.json`](evidence/03_stage2_multiturn.json) |
| 04 — Fase 3: Planificación de cómputo | WARM | **0.740 tok/s** (2.68×) | 2004 ms | 2.77 GB | 0.0 MB | 0 | [`04_stage3_compute.json`](evidence/04_stage3_compute.json) |
| 05 — Fase 4: Pipeline de verificación | WARM | **0.840 tok/s** (3.04×) | 1704 ms | 2.77 GB | 0.0 MB | 0 | [`05_stage4_pipeline.json`](evidence/05_stage4_pipeline.json) |
| 06 — Fase 5: Ruta de memoria optimizada | WARM | **0.873 tok/s** (3.16×) | 1470 ms | 2.76 GB | 0.0 MB | 0 | [`06_stage5_mempath.json`](evidence/06_stage5_mempath.json) |
| 07 — Fase 6: Pico calibrado (tibio) | WARM | **0.902 tok/s** (3.27×) | 1329 ms | 2.77 GB | 0.0 MB | 0 | [`07_stage6_peak_warm.json`](evidence/07_stage6_peak_warm.json) |
| 08 — Fase 7: I/O paralelo en flash (pico tibio) | WARM | **1.032 tok/s** (2.16× tibio / 3.74× vs. frío) | 1202 ms | 2.77 GB | 0.0 MB | 0 | [`10_stage7_parallel_io_peak_warm.json`](evidence/10_stage7_parallel_io_peak_warm.json) |
| 09 — Fase 8: Aceleración de cómputo ARM64 | COLD | **0.803 tok/s** (2.91× frío; prefill `22.48 s` / `1.38 tok/s`) | 1452 ms | 2.76 GB | 0.0 MB | 0 | [`11_stage8_arm64_compute_cold.json`](evidence/11_stage8_arm64_compute_cold.json) |

---

## 2. Prueba de Concepto en Vivo — Conversación Multi-Turno Offline

Grabada de principio a fin en **Modo Avión verificado** sobre un proceso persistente (sin reiniciar el motor entre turnos), demostrando memoria conversacional real, aceleración en caché tibio y estabilidad de kernel:

| Turno | Entrada → Salida | Prefill | Velocidad | `p95` | Caché | RAM (`PSS`) | Swap / `MajFlt` |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| Turno #1 (FRÍO) | 90 → 9 tok | 66.25 s | **0.469 tok/s** | 2546 ms | 33.1% | 2.77 GB | 0.0 MB / 0 |
| Turno #2 (TIBIO) | 37 → 34 tok | 38.20 s | **0.634 tok/s** | 1825 ms | 71.3% | 2.79 GB | 0.0 MB / 0 |

**Transcripción verificada de la sesión ([`08_live_demo_offline_2turn.json`](evidence/08_live_demo_offline_2turn.json)):**

> **Turno #1 — Usuario:** Un granjero tiene 17 ovejas y mueren todas menos 9. ¿Cuántas le quedan? Explícalo en una frase  
> **Modelo 30.5B:** Le quedan 9 ovejas.

> **Turno #2 — Usuario:** Si después compra 5 más y regala la mitad del total, ¿con cuántas se queda?  
> **Modelo 30.5B:** Después de comprar 5 ovejas, tiene 14 en total, y al regalar la mitad, se queda con 7 ovejas.


---

## 3. Prueba de Resistencia Sostenida (3 Turnos Abiertos — 165+ Tokens)

Sesión continua con cambio de dominio temático entre turnos para validar estabilidad de memoria y ausencia de fugas bajo carga prolongada ([`09_live_endurance_3turn.json`](evidence/09_live_endurance_3turn.json)):

| Turno | Entrada → Salida | Prefill | Velocidad | `p95` | Caché | RAM (`PSS`) | Swap / `MajFlt` |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| Turno #1 (FRÍO) | 75 → 64 tok | 56.39 s | 0.607 tok/s | 2435 ms | 69.6% | 2.80 GB | 0.0 MB / 0 |
| Turno #2 (TIBIO) | 38 → 43 tok | 46.45 s | 0.629 tok/s | 1858 ms | 74.2% | 2.81 GB | 0.0 MB / 0 |
| Turno #3 (TIBIO) | 29 → 58 tok | 36.32 s | 0.473 tok/s | 2741 ms | 62.1% | 2.82 GB | 0.0 MB / 0 |

---

## 4. Entorno de Hardware y Verificación Criptográfica

* **Dispositivo:** vivo Y53s (`V2058`, 2021) — Octa-core ARM64 (`aarch64`), almacenamiento UFS 2.1, Android 13 stock sin root (`uid` estándar de aplicación).
* **Separación honesta de métricas:** **`0.902 tok/s`** representa el pico en benchmark repetido tibio; **`0.634 tok/s`** representa el pico en turno corto tibio (34 tok); **`~0.56 tok/s`** representa el ritmo sostenido ponderado en 3 turnos abiertos (165 tok en ~296.4 s).
* **Verificación de integridad:** Todos los archivos de evidencia y este documento están sellados en `SHA256SUMS.txt`. Para verificar que ningún dato fue alterado:

```bash
sha256sum -c SHA256SUMS.txt
```

---

## 5. Próxima Fase — Migración a x86_64

El mismo motor de orquestación en C/C++ está en preparación para validación sobre arquitectura **x86_64 (Linux + SSD NVMe PCIe)**, trasladando la prueba de concepto móvil a hardware de escritorio y servidores de borde.

**Contacto profesional / colaboración:** Néstor Zapata — GAZA Laboratorios (Durango, México).
