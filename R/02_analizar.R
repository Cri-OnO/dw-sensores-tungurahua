# Ejecutar desde la raíz del proyecto. Lee el CSV sin usar la verdad del generador.
library(data.table)
library(ggplot2)
library(naniar)
library(mice)
set.seed(20261211)
dir.create("resultados", showWarnings = FALSE)
dir.create("evidencias/graficos", recursive=TRUE, showWarnings=FALSE)
archivo <- "datos/sensores_simulados.csv.gz"
con <- gzfile(archivo, "rt")
datos <- as.data.table(read.csv(con))
close(con)
vars <- c("temperatura", "humedad", "pm", "co2")
nombres <- c(temperatura="Temperatura (°C)", humedad="Humedad (%)", pm="PM2.5 (µg/m³)", co2="CO2 (ppm)")
stopifnot(all(c("minuto", vars) %in% names(datos)), !anyNA(datos$minuto), !anyDuplicated(datos$minuto))
guardar <- function(x, nombre) fwrite(x, file.path("resultados", nombre))
grafico <- function(p, nombre, ancho=8, alto=3.6) {
  ggsave(file.path("evidencias/graficos", nombre), p, width=ancho, height=alto, dpi=200, bg="white")
}
theme_set(theme_minimal(base_size=12) + theme(panel.grid.minor=element_blank(),
  plot.title=element_text(face="bold"), legend.position="bottom"))
auditoria <- as.data.table(naniar::miss_var_summary(datos[, ..vars]))
guardar(auditoria, "auditoria.csv")
muestra <- as.data.frame(datos[sample(.N, min(.N, 700L)), ..vars])
names(muestra) <- c("Temperatura","Humedad","PM2.5","CO2")
grafico(naniar::vis_miss(muestra, show_perc=FALSE, show_perc_col=FALSE) +
  labs(x=NULL,y="Minutos muestreados") +
  scale_fill_manual(values=c("TRUE"="#153b59","FALSE"="#e0e9eb"),
                    breaks=c("TRUE","FALSE"),labels=c("Faltante","Presente"),name=NULL),
  "mapa_ausencias.png", 7.8, 3.1)

# Contraste por variable entre una probabilidad constante y un patrón horario de 24 horas.
datos[, c("seno","coseno") := .(sin(2*pi*minuto/1440), cos(2*pi*minuto/1440))]
diagnostico <- rbindlist(lapply(vars, function(v) {
  indicador <- is.na(datos[[v]])
  base <- glm(indicador ~ 1, family=binomial(), data=datos)
  hora <- glm(indicador ~ seno + coseno, family=binomial(), data=datos)
  lrt <- anova(base, hora, test="LRT")
  data.table(variable=v, chi2=lrt$Deviance[2], gl=lrt$Df[2], p=lrt[["Pr(>Chi)"]][2],
    prob_min=100*min(fitted(hora)), prob_max=100*max(fitted(hora)))
}))
diagnostico[, p_holm := p.adjust(p, method="holm")]
guardar(diagnostico, "mecanismo.csv")

limites <- function(x) {
  centro <- median(x, na.rm=TRUE)
  mad0 <- mad(x, constant=1, na.rm=TRUE)
  if (!is.finite(mad0) || mad0 == 0) stop("La MAD debe ser positiva")
  data.table(centro=centro, mad=mad0, inferior=centro-3.5*mad0/0.67448975, superior=centro+3.5*mad0/0.67448975)
}
acotar <- function(x, topes) pmin(topes$superior, pmax(topes$inferior, x))
topes <- limites(datos$pm)
datos[, atipico := !is.na(pm) & (pm < topes$inferior | pm > topes$superior)]
topes[, marcados := sum(datos$atipico)]
guardar(topes, "limites_pm.csv")
central <- function(x) data.table(filas=length(x), observados=sum(!is.na(x)), media=mean(x,na.rm=TRUE), mediana=median(x,na.rm=TRUE))
impacto <- rbindlist(list(Original=central(datos$pm), Eliminación=central(datos[atipico==FALSE,pm]),
  Winsorización=central(acotar(datos$pm,topes))), idcol="tratamiento")
guardar(impacto, "impacto_pm.csv")
centrales <- melt(impacto, id.vars="tratamiento",measure.vars=c("media","mediana"))
centrales[,tratamiento:=factor(tratamiento,levels=impacto$tratamiento)]
grafico(ggplot(centrales,aes(tratamiento,value,colour=variable,shape=variable))+
  geom_point(size=3.5,position=position_dodge(width=0.44))+
  scale_colour_manual(values=c(media="#08766f", mediana="#9d4717"))+
  labs(x=NULL,y="PM2.5 (µg/m³)",colour=NULL,shape=NULL), "impacto_pm.png",7.8,3)

imputar <- function(x, seed) {
  metodo <- mice::make.method(x)
  metodo[] <- ""
  metodo[vars] <- "pmm"
  mice::mice(as.data.frame(x), m=5, maxit=5, method=metodo, donors=5, seed=seed, printFlag=FALSE)
}
# Validación: reservar primero los valores conocidos; los límites y modelos sólo ven el resto.
columnas <- c(vars,"seno","coseno")
sub <- datos[sample(.N,min(.N,5000L)), ..columnas]
ocultos <- setNames(lapply(vars,function(v) {
  obs <- which(!is.na(sub[[v]])); sample(obs,floor(length(obs)*0.1))
}), vars)
verdad <- lapply(vars, function(v) sub[[v]][ocultos[[v]]]); names(verdad) <- vars
for (v in vars) set(sub, ocultos[[v]], v, NA_real_)
lim_val <- limites(sub$pm)
sub[,pm:=acotar(pm,lim_val)]
verdad$pm <- acotar(verdad$pm,lim_val)
mod <- imputar(sub, 123)
juegos <- mice::complete(mod, "all")
evaluacion <- rbindlist(lapply(vars,function(v) {
  idx <- ocultos[[v]]
  # El predictor horario simple se fija antes de calcular los errores.
  simple_x <- if (v %in% c("temperatura","humedad")) "seno" else "coseno"
  simple <- lm(reformulate(simple_x,v),data=sub)
  predictores <- setdiff(columnas,v)
  base <- copy(sub)
  for (p in predictores) set(base,which(is.na(base[[p]])),p,median(base[[p]],na.rm=TRUE))
  multiple <- lm(reformulate(predictores,v),data=base)
  pred <- list(Mediana=rep(median(sub[[v]],na.rm=TRUE),length(idx)),
    Simple=predict(simple,sub[idx]),Multiple=predict(multiple,base[idx]),
    MICE=rowMeans(sapply(juegos,function(x) x[[v]][idx])))
  rbindlist(lapply(names(pred),function(k) data.table(variable=v, metodo=k,
    n=length(idx), rmse=sqrt(mean((pred[[k]]-verdad[[v]])^2)))))
}))
guardar(evaluacion, "rmse.csv")
evaluacion[,sensor:=factor(nombres[variable],levels=nombres)]
grafico(ggplot(evaluacion,aes(factor(metodo,levels=c("Mediana","Simple","Multiple","MICE")),rmse,fill=metodo))+
  geom_col(width=.64)+facet_wrap(~sensor,scales="free_y",nrow=2)+
  scale_fill_manual(values=c(Mediana="#9aabb1",Simple="#6c849a",Multiple="#174763",MICE="#08766f"))+
  scale_x_discrete(labels=c(Multiple="Múltiple"))+guides(fill="none")+labs(x=NULL,y="RMSE"),"rmse.png",7.8,4.3)
# Reparación final de toda la serie. Se entrega una de las cinco realizaciones de PMM;
# el promedio de cinco predicciones sólo se usa para puntuar en la evaluación.
entrada <- copy(datos[, ..columnas]); entrada[,pm:=acotar(pm,topes)]
final <- imputar(entrada,2026)
completo <- as.data.table(mice::complete(final,1))[, ..vars]
for (v in vars) {
  stopifnot(!anyNA(completo[[v]]), isTRUE(all.equal(completo[[v]][!is.na(entrada[[v]])],na.omit(entrada[[v]]) |> as.numeric())))
  set(completo,j=paste0(v,"_imputado"),value=is.na(entrada[[v]]))
}
completo[,minuto:=datos$minuto]
completo[,pm_winsorizado:=datos$atipico]
setcolorder(completo,c("minuto",vars))
fwrite(completo,"datos/sensores_tratados.csv.gz")
writeLines(capture.output(sessionInfo()),"resultados/sesion_R.txt")
