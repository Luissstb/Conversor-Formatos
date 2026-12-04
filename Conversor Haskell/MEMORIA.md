# Conversor de Formatos de Ficheros en Haskell
**Asignatura:** Modelos Avanzados de Computación (Universidad de Huelva)
**Autor:** Luis Torvisco Bermejo

---

## 1. Arquitectura y Diseño del Programa

Para evitar implementar $n \cdot (n - 1)$ conversiones directas entre formatos, el sistema utiliza una **representación interna común** definida en `Tipos.hs`:

    data Valor = VString String | VInt Integer | VFloat Double | VBool Bool
    type Campo     = (String, Valor)
    type Registro  = [Campo]
    type Documento = [Registro]

Esta arquitectura desacopla la lectura de la escritura, reduciendo el desarrollo a $2n$ funciones (un parseador y un formateador por cada formato soportado):

- **`Tipos.hs`**: Define los tipos primitivos (`VString`, `VInt`, `VFloat`, `VBool`), el tipo `Documento` y la estructura `Opciones` para los parámetros opcionales.
- **`Parseadores.hs`**: Implementa `parsear`, `parsearJSON`, `parsearCSV`, `parsearKV` y `parsearXML`. Todos los parseadores están programados desde cero sin librerías externas de parseo y emplean **recursividad explícita** tanto en el recorrido de registros/filas/bloques/etiquetas como en el análisis léxico de cadenas y valores.
- **`Formateadores.hs`**: Implementa `formatear`, `formatearJSON`, `formatearCSV`, `formatearKV` y `formatearXML`. Toma el orden de claves del primer registro como esquema de referencia para garantizar que las columnas salgan alineadas en CSV, KV y XML aunque los objetos JSON de entrada tengan sus claves en distinto orden.
- **`Main.hs`**: Interfaz de línea de comandos principal (`conversor`) con validación de argumentos, codificación UTF-8 y mensajes de progreso paso a paso por consola.
- **`MainParalelo.hs`**: Versión concurrente por lotes de directorios (`conversor_paralelo`) que reparte la carga entre hilos ligeros (`Control.Concurrent.forkIO`) sincronizados con `MVar`.

---

## 2. Compilación

En GNU/Linux (Pop!_OS con GHC 9.4.7):

    # Compilar versión estándar
    ghc -O2 -Wall Main.hs -o conversor

    # Compilar versión concurrente por lotes (con runtime multihilo)
    ghc -O2 -Wall -threaded -rtsopts MainParalelo.hs -o conversor_paralelo

---

## 3. Manual de Uso y Ejemplos

### 3.1. Conversión individual (`conversor`)

Sintaxis:

    ./conversor <fichero-entrada> <formato-entrada> <formato-salida> <fichero-salida> [opciones]

Formatos admitidos: `JSON`, `CSV`, `KV` y `XML`.

Ejemplos de ejecución con los ficheros de prueba incluidos:

    # JSON -> CSV
    ./conversor ejemplos/biblioteca.json JSON CSV salida/biblioteca.csv

    # CSV -> JSON
    ./conversor ejemplos/empleados.csv CSV JSON salida/empleados.json

    # KV -> CSV
    ./conversor ejemplos/planetas.kv KV CSV salida/planetas.csv

    # JSON -> XML (4.º formato adicional)
    ./conversor ejemplos/vehiculos.json JSON XML salida/vehiculos.xml

    # XML -> CSV
    ./conversor salida/vehiculos.xml XML CSV salida/vehiculos_desde_xml.csv

### 3.2. Parámetros opcionales de personalización

- `--comilla-simple`: Utiliza comilla simple (`'`) en lugar de comilla doble (`"`) para delimitar cadenas.
- `--decimales=N`: Formatea los números decimales (`VFloat`) con exactamente `N` cifras tras el punto.
- `--compacto`: Genera la salida JSON en formato compacto (una sola línea sin saltos ni sangría).

Ejemplo combinado:

    ./conversor ejemplos/planetas.kv KV JSON salida/planetas_compacto.json --compacto --decimales=1

---

## 4. Procesamiento Paralelo por Lotes e Informe Comparativo

El ejecutable `conversor_paralelo` procesa directorios completos filtrando automáticamente los ficheros cuya extensión coincida con `<formato-entrada>`:

    # Ejecución secuencial (1 hilo)
    ./conversor_paralelo lote_json JSON CSV lote_out_seq --secuencial

    # Ejecución paralela en todos los núcleos disponibles
    ./conversor_paralelo lote_json JSON CSV lote_out_par +RTS -N

### Resultados del Benchmark (Lote de 150 ficheros JSON -> CSV)

- **Entorno:** Pop!_OS (Linux x86_64), GHC 9.4.7 (`-O2 -threaded`), 12 hilos (`+RTS -N`).
- **Carga:** 150 ficheros JSON (525 registros totales parseados y exportados a CSV).

| Modo de Ejecución | Hilos Activos | Tiempo Total (s) | Tiempo Total (ms) | Aceleración (Speedup) |
| :--- | :---: | :---: | :---: | :---: |
| Secuencial (`--secuencial`) | 1 | 0.01755 s | 17.55 ms | 1.00x (Base) |
| Paralelo (`+RTS -N`) | 12 | 0.00808 s | 8.08 ms | 2.17x |

**Conclusión:** Mediante `forkIO` y un pool limitado por `MVar` al número de capacidades del procesador (`getNumCapabilities`), la ejecución paralela reduce el tiempo total a menos de la mitad (**2,17x más rápida**), evitando además el entrelazado de salidas por consola gracias a un cerrojo (`MVar ()`).
