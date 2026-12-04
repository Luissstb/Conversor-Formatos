# Conversor de Formatos de Ficheros en Haskell

Herramienta de línea de comandos (CLI) desarrollada íntegramente en **Haskell puro** —sin librerías externas de parseo o serialización— para transformar datos estructurados entre **JSON**, **CSV**, **KV (Clave-Valor)** y **XML**, incluyendo procesamiento concurrente por lotes.

---

## Características principales

* **Arquitectura escalable ($2n$):** Utiliza una representación interna común (AST tipado en `Tipos.hs`) que evita implementar $n(n-1)$ conversores directos entre formatos.
* **Parseadores 100 % recursivos:** Implementados desde cero mediante recursión explícita y ajuste de patrones (*pattern matching*) para JSON, CSV, KV y XML simplificados.
* **Tipado fuerte:** Distingue internamente entre enteros (`VInt`), coma flotante con signo (`VFloat`), booleanos (`VBool`) y cadenas (`VString`).
* **Robustez multiplataforma:** Fuerza codificación UTF-8, elimina automáticamente marcas BOM (`\xFEFF`), soporta saltos de línea Windows (`CRLF`) y Unix (`LF`), y alinea claves de objetos JSON aunque aparezcan en distinto orden.
* **Personalización mediante flags:** Permite alternar comillas simples o dobles, fijar la precisión decimal y generar JSON compacto.
* **Concurrencia real por lotes:** Versión paralela (`MainParalelo.hs`) que procesa directorios completos repartiendo cada fichero en hilos ligeros (`forkIO`) sincronizados mediante `MVar`.

---

## Estructura del repositorio

```text
├── Tipos.hs           # Representación interna común (AST) y configuración de opciones
├── Parseadores.hs     # Parseadores recursivos propios (JSON, CSV, KV, XML)
├── Formateadores.hs   # Generadores de salida parametrizables para cada formato
├── Main.hs            # Ejecutable CLI secuencial (conversor)
├── MainParalelo.hs    # Ejecutable CLI concurrente por lotes (conversor_paralelo)
├── MEMORIA.md         # Memoria técnica detallada e informe comparativo
├── ejemplos/          # Ficheros de prueba de entrada en distintos formatos
└── salida/            # Resultados generados y verificados
```

---

## Compilación

Requiere **GHC** (probado con GHC 9.4.7) y únicamente módulos de la librería estándar (`base`, `directory`, `filepath`, `time`):

```bash
# Versión secuencial
ghc -O2 -Wall Main.hs -o conversor

# Versión paralela (con soporte multicore)
ghc -O2 -threaded -rtsopts -Wall MainParalelo.hs -o conversor_paralelo
```

---

## Uso y ejemplos

### 1. Conversión individual (`conversor`)

```bash
./conversor <fichero-entrada> <formato-entrada> <formato-salida> <fichero-salida> [opciones]
```

**Formatos admitidos:** `JSON`, `CSV`, `KV`, `XML`

**Opciones disponibles:**
* `--comilla-simple`: Usa comilla simple (`'`) en lugar de doble (`"`) para cadenas.
* `--decimales=N`: Formatea los números de coma flotante con `N` cifras decimales.
* `--compacto`: Genera la salida JSON en una única línea sin indentación.

**Ejemplos:**

```bash
# JSON a CSV
./conversor ejemplos/biblioteca.json JSON CSV salida/biblioteca.csv

# KV a JSON compacto con 2 decimales
./conversor ejemplos/planetas.kv KV JSON salida/planetas_compacto.json --compacto --decimales=2

# JSON a XML y reconstrucción inversa a CSV
./conversor ejemplos/vehiculos.json JSON XML salida/vehiculos.xml
./conversor salida/vehiculos.xml XML CSV salida/vehiculos_desde_xml.csv
```

### 2. Conversión paralela por lotes (`conversor_paralelo`)

Procesa todos los ficheros de un directorio de entrada que coincidan con el formato indicado utilizando todos los núcleos disponibles (`+RTS -N`):

```bash
./conversor_paralelo <dir-entrada> <formato-entrada> <formato-salida> <dir-salida> [opciones] +RTS -N
```

**Ejemplo:**

```bash
./conversor_paralelo ejemplos JSON CSV salida_lote +RTS -N
```

---

## Rendimiento: Secuencial vs. Paralelo

Comparativa medida procesando un lote de 12 ficheros en ejecución multicore (`+RTS -N`):

| Modalidad | Tiempo medio | Aceleración (*Speedup*) |
| :--- | :---: | :---: |
| **Secuencial** (`conversor`) | 17,55 ms | 1,00× |
| **Paralelo** (`conversor_paralelo`) | 8,08 ms | **2,17×** |

---

## Autor

**Luis Torvisco Bermejo** — Proyecto desarrollado para la asignatura *Modelos Avanzados de Computación* (Universidad de Huelva).
