# Datos atípicos y faltantes en sensores ambientales

Práctica de Ciencia de Datos de **Cristopher Freire** para la Universidad Indoamérica. La guía propone sensores de Tungurahua sin adjuntar registros de campo. Los datos de este proyecto son **simulados**. [Abrir el informe en PDF](docs/Informe_Sensores_Tungurahua.pdf).

## Organización del repositorio

| Carpeta | Contenido |
| --- | --- |
| [docs](docs/) | Informe técnico en PDF con portada institucional. |
| [evidencias](evidencias/) | Gráficos del análisis y capturas de RStudio. |
| [R](R/) | Scripts para generar los datos y reproducir el análisis. |
| [datos](datos/) | Series simuladas original y tratada, en CSV comprimido. |
| [resultados](resultados/) | Tablas de auditoría, diagnóstico, tratamiento y evaluación, y versiones de R. |

## Datos y resultados

- `datos/sensores_simulados.csv.gz` contiene las 100.800 lecturas originales con faltantes y picos.
- `datos/sensores_tratados.csv.gz` conserva una fila por minuto y las cuatro variables completas. Las columnas con sufijo `_imputado` señalan valores completados mediante MICE-PMM. `pm_winsorizado` señala un valor observado que superó los límites MAD.
- `resultados/` también contiene los porcentajes de ausencia, pruebas de asociación horaria, límites MAD, tablas de tendencia central y RMSE y las versiones utilizadas.

## Cómo reproducirlo

Con R 4.6 y el directorio de trabajo en la raíz del proyecto, ejecutar en R o RStudio:

```r
install.packages(c("data.table", "ggplot2", "naniar", "mice"))
source("R/01_generar.R", encoding = "UTF-8")  # Opcional si ya se descargó el CSV
source("R/02_analizar.R", encoding = "UTF-8")
```

El índice `minuto` empieza en cero y avanza cada minuto durante 70 días. `temperatura` usa °C, `humedad` porcentaje relativo, `pm` PM2.5 en µg/m³ y `co2` ppm. Se definió un ciclo diario sintético, se añadieron picos de PM2.5 y se ocultaron valores de PM2.5 con probabilidades dependientes de la hora. Las otras tres variables perdieron un 4 % de sus valores mediante selección uniforme.

El script audita el CSV con naniar y contrasta la asociación entre las ausencias y la hora mediante regresión logística y corrección de Holm. Compara la eliminación de filas y la winsorización de PM2.5 con el mismo umbral MAD. Evalúa mediana, regresiones simple y múltiple y MICE-PMM sobre los mismos valores ocultos. Para PM2.5 el objetivo del RMSE está en la escala winsorizada. La imputación final utiliza toda la serie. Las semillas están fijadas en ambos scripts.
