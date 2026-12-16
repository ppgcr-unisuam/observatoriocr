# Regressão: sem franquia, os textos já em inglês continuam disponíveis.
source("Scripts/classificar-ods.R")
en <- "Effects of physical activity on the quality of life of older adults"
pt <- "Efeitos da atividade física na qualidade de vida de idosos"
x <- c(en, pt, en)
sem_cota <- function(textos) {
  stopifnot(identical(textos, pt))
  resumos_em_ingles_ods(textos, tempfile(), online = TRUE, configuracao = "",
                        autenticar = function() stop("Chamada indevida ao Google"))
}
y <- preparar_textos_ods(x, reconhecer = function(u) u == en, traduzir = sem_cota)
stopifnot(identical(y, c(en, NA_character_, en)))
if (Sys.info()[["sysname"]] == "Darwin") {
  stopifnot(identical(ingles_local_ods(c(en, pt)), c(TRUE, FALSE)),
            identical(ingles_local_ods(en), TRUE))
}

# O título substitui resumos ausentes mesmo com DOI, em qualquer estado da consulta.
dados <- data.frame(id_producao = 1:6, DOI = letters[1:6],
                    resumo = c(NA, " ", NA, en, NA, NA),
                    Título = c(pt, en, pt, "Ignorar", " ", NA),
                    fonte = c(NA, NA, NA, "Crossref", NA, NA),
                    falha = c(FALSE, TRUE, NA, FALSE, TRUE, NA))
saida <- classificar_ods(dados, preparar = function(x) {
  stopifnot(identical(x, c(pt, en, pt, en)))
  rep(NA_character_, length(x))
})
stopifnot(identical(saida$DOI, dados$DOI),
          all(saida$Fonte[1:3] == "Título (Sucupira)"),
          saida$Fonte[4] == "Crossref",
          all(saida$ODS[1:4] == "Tradução pendente"),
          saida$ODS[5] == "Falha na consulta",
          saida$ODS[6] == "Consulta pendente")
