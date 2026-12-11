# Ejecutar desde la raíz del proyecto. Datos sintéticos de un sensor, un registro por minuto.
library(data.table)
dir.create("datos", showWarnings = FALSE)
set.seed(42)
n <- 100800L
minuto <- 0:(n - 1L)
fase <- 2 * pi * (minuto %% 1440L) / 1440
temperatura <- 17 + 5 * sin(fase) + rnorm(n)
humedad <- 75 - 1.5 * (temperatura - 17) + rnorm(n, 0, 4)
co2 <- 450 + 25 * cos(fase) + rnorm(n, 0, 15)
pm <- pmax(1, 17 + 0.4 * (humedad - 75) + 0.1 * (co2 - 450) + rnorm(n, 0, 3))
datos <- data.table(minuto, temperatura, humedad, pm, co2)
datos[sample(n, 1000L), pm := pm + 100]
datos[runif(n) < plogis(-2 + 1.6 * cos(fase)), pm := NA_real_]
for (v in c("temperatura", "humedad", "co2")) set(datos, sample(n, 0.04 * n), v, NA_real_)
fwrite(datos, "datos/sensores_simulados.csv.gz", na = "")
