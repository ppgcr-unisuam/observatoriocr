# Simular recusa do Google e retomada sem fazer chamadas externas.
source("Scripts/classificar-ods.R")
testar_retomada <- function(etapa) {
  arquivo <- tempfile()
  on.exit(unlink(arquivo))
  textos <- paste0(seq_len(12), strrep("á", 40000))
  falhar <- TRUE
  enviados <- character()
  processar <- function() resumos_em_ingles_ods(
    textos, arquivo, online = TRUE, autenticar = function() NULL,
    detectar = function(x) {
      stopifnot(all(nchar(x) == 300))
      if (falhar && etapa == "detectar" && length(x) == 2) stop("HTTP 429")
      data.frame(language = rep("pt", length(x)))
    },
    traduzir = function(x, target, format) {
      if (falhar && etapa == "traduzir" && length(x) == 2) stop("Quota exceeded")
      enviados <<- c(enviados, x)
      data.frame(translatedText = paste0("en-", x))
    }
  )
  parcial <- suppressWarnings(processar())
  stopifnot(identical(which(is.na(parcial)), 11:12), nrow(readRDS(arquivo)) == 10)
  falhar <- FALSE
  stopifnot(identical(processar(), paste0("en-", textos)),
            identical(processar(), paste0("en-", textos)), identical(enviados, textos))
}
testar_retomada("detectar")
testar_retomada("traduzir")
