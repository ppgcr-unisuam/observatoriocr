# Testes sem rede, com cache e controle de consumo temporários.
source("Scripts/classificar-ods.R")
mes <- format(Sys.time(), "%Y-%m", tz = "America/Los_Angeles")
stopifnot(cota_ods(mes, "") == 0, cota_ods(mes, "2000-01:123") == 0,
          cota_ods(mes, paste0(mes, ":500000")) == 450000,
          cota_ods(mes, paste0(mes, ":-1")) == 0)
controle <- tempfile()
arquivo <- tempfile()
registro <- file.path(controle, paste0(mes, ".rds"))
enviados <- 0
contar <- function(x) {
  enviados <<- enviados + sum(nchar(x))
  stopifnot(readRDS(registro) == enviados)
}
rodar <- function(x, teto, falhar = FALSE) {
  resumos_em_ingles_ods(x, arquivo, TRUE, autenticar = function() NULL,
    detectar = function(x) {
      contar(x)
      stopifnot(all(nchar(x) <= 300))
      data.frame(language = ifelse(x == "hello", "en", "pt"))
    },
    traduzir = function(x, target, format) {
      contar(x)
      if (falhar) stop("falha simulada")
      data.frame(translatedText = paste0("en-", x))
    }, controle = controle, configuracao = paste0(mes, ":", teto))
}
bloqueado <- function() stop("Autenticação indevida")
stopifnot(is.na(resumos_em_ingles_ods("fora", arquivo, TRUE, bloqueado,
                                    controle = controle, configuracao = "")))
longo <- strrep("á", 310)
stopifnot(identical(rodar(c(longo, "oi", "oi"), 4), c(NA, "en-oi", "en-oi")),
          enviados == 4, is.na(rodar("oi!", 4)), enviados == 4,
          rodar("hello", 14) == "hello", enviados == 9,
          rodar(longo, 619) == paste0("en-", longo), enviados == 619,
          rodar(longo, 0) == paste0("en-", longo), enviados == 619)
unlink(arquivo)
stopifnot(is.na(rodar("oi", 619)), enviados == 619)
dir.create(file.path(controle, "em-uso"))
stopifnot(is.na(suppressWarnings(rodar("oi", 630))), enviados == 619)
unlink(file.path(controle, "em-uso"), recursive = TRUE)
stopifnot(inherits(try(rodar("oi", 623, TRUE), silent = TRUE), "try-error"),
          enviados == 623, is.na(rodar("oi", 623)), readRDS(registro) == 623)
unlink(controle, recursive = TRUE)
