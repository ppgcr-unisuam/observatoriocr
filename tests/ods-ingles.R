# Executar da raiz com Rscript --vanilla tests/ods-ingles.R
source("Scripts/classificar-ods.R")
arquivo <- tempfile()
controle <- tempfile()
cota <- paste0(format(Sys.time(), "%Y-%m", tz = "America/Los_Angeles"), ":450000")
en <- "Climate change and global warming are environmental risks."
pt <- "Erradicação da pobreza e da fome."
es <- "Educación de calidad."
textos <- c(en, pt, es, pt)
traducao <- c("Eradication of poverty and hunger.", "Quality education.")
preparar <- function(x) resumos_em_ingles_ods(
  x, arquivo, online = TRUE, controle = controle, configuracao = cota, autenticar = function() NULL,
  detectar = function(lote) {
    stopifnot(identical(lote, unique(textos)))
    data.frame(language = c("en", "pt", "es"))
  },
  traduzir = function(lote, target, format) {
    stopifnot(identical(lote, c(pt, es)), target == "en", format == "text")
    data.frame(translatedText = traducao)
  }
)
esperado <- c(en, traducao, traducao[1])
stopifnot(identical(preparar(textos), esperado),
          identical(preparar(rev(textos)), rev(esperado)))
dados <- data.frame(id_producao = 1:7, DOI = letters[1:7], fonte = "Crossref",
                    resumo = c(NA, en, "Novo", pt, es, pt, " "), falha = FALSE)
resultado <- classificar_ods(dados, function(x) resumos_em_ingles_ods(x, arquivo, FALSE))
referencia <- classificar_ods(data.frame(id_producao = 1:4, DOI = dados$DOI[c(2,4,5,6)], fonte = "Crossref",
                                         resumo = esperado, falha = FALSE), identity)
stopifnot(identical(resultado$DOI, dados$DOI),
          identical(which(resultado$analisado), c(2L,4L,5L,6L)),
          identical(resultado$ODS[resultado$analisado], referencia$ODS),
          any(startsWith(referencia$ODS, "ODS ")),
          resultado$ODS[3] == "Tradução pendente",
          all(resultado$ODS[c(1,7)] == "Resumo indisponível"))
unlink(arquivo)

# Um DOI compartilhado gera uma consulta e duas classificações. Títulos repetidos
# sem DOI também preservam seus IDs, mesmo com vários detalhes por produção.
source("Scripts/resumos-ods.R")
detalhes <- data.frame(
  `ID da Produção` = c("1","1","2","3","4","5","6"),
  `Nome da Produção` = c("A","A","B",pt,pt,en," "),
  `Ano da Produção` = "2025", `Tipo de Produção` = "Bibliográfica",
  `Item de Detalhamento` = c("Outro","Número do DOI","URL do DOI","Outro",
                              "Número do DOI","Outro","Outro"),
  `Valor do Item de Detalhamento` = c(NA,"10.1234/test","https://doi.org/10.1234/test",
                                      NA,"inválido",NA,NA), check.names = FALSE)
p <- producao_ods(detalhes)
r <- resumos_ods(p$DOI, arquivo, TRUE, function(dois) {
  stopifnot(identical(dois, "10.1234/test"))
  data.frame(DOI = dois, resumo = es, fonte = "Crossref", falha = FALSE, data = Sys.Date())
})
unlink(arquivo)
entradas <- dplyr::left_join(p, r, by = "DOI", na_matches = "never")
entradas <- entradas[order(entradas$id_producao), ]
saida <- classificar_ods(entradas, function(x) {
  stopifnot(identical(x, c(es, es, pt, pt, en)))
  resumos_em_ingles_ods(x, arquivo, TRUE, controle = controle, configuracao = cota,
                        function() NULL, function(lote) {
    stopifnot(identical(lote, c(es, pt, en)))
    data.frame(language = c("es","pt","en"))
  }, function(lote, target, format) {
    stopifnot(identical(lote, c(es, pt)))
    data.frame(translatedText = rev(traducao))
  })
})
stopifnot(identical(saida$id_producao, as.character(1:6)),
          identical(saida$ODS[1:5], referencia$ODS[c(3,3,2,2,1)]),
          all(saida$Fonte[3:5] == "Título (Sucupira)"),
          saida$ODS[6] == "Título indisponível", !saida$analisado[6])
unlink(arquivo)
unlink(controle, recursive = TRUE)
