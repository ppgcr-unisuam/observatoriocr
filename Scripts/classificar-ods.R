# Configure GL_AUTH em ~/.Renviron com o caminho do JSON fora do projeto.
autenticar_ods <- function() {
  if (!requireNamespace("googleLanguageR", quietly = TRUE)) {
    stop("Instale googleLanguageR para detectar o idioma dos textos ODS.")
  }
  chave <- Sys.getenv("GL_AUTH", unset = Sys.getenv("GOOGLE_APPLICATION_CREDENTIALS"))
  if (!nzchar(chave) || !file.exists(chave)) {
    stop("Defina GL_AUTH com o caminho do JSON da conta de serviço do Google Cloud.")
  }
  googleLanguageR::gl_auth(path.expand(chave))
}

# Em ~/.Renviron, informe o mês e o teto TOTAL reservado ao projeto, por exemplo
# ODS_GOOGLE_COTA=2026-12:400000. Use apenas o saldo gratuito disponível.
# Sem confirmação mensal, só há detecção local e leitura das traduções salvas.
cota_ods <- function(mes, configuracao = Sys.getenv("ODS_GOOGLE_COTA")) {
  if (!grepl(paste0("^", mes, ":[0-9]{1,6}$"), configuracao)) return(0)
  min(450000, as.numeric(sub(".*:", "", configuracao)))
}

resumos_em_ingles_ods <- function(textos, arquivo = "cache/ods-ingles.rds",
                                  online = curl::has_internet(),
                                  autenticar = autenticar_ods,
                                  detectar = googleLanguageR::gl_translate_detect,
                                  traduzir = googleLanguageR::gl_translate,
                                  controle = ".ods-consumo",
                                  configuracao = Sys.getenv("ODS_GOOGLE_COTA")) {
  cache <- if (file.exists(arquivo)) readRDS(arquivo) else
    data.frame(original = character(), idioma = character(), ingles = character())
  resultado <- function() cache$ingles[match(textos, cache$original)]
  novos <- setdiff(textos, cache$original)
  mes_atual <- function() format(Sys.time(), "%Y-%m", tz = "America/Los_Angeles")
  mes <- mes_atual()
  limite <- cota_ods(mes, configuracao)
  if (!length(novos) || !limite || !online) return(resultado())

  # Separado do cache para que uma limpeza não libere novamente a franquia.
  dir.create(controle, recursive = TRUE, showWarnings = FALSE)
  trava <- file.path(controle, "em-uso")
  if (!dir.create(trava, showWarnings = FALSE)) {
    warning("Controle de consumo ODS ocupado ou indisponível. Nenhum envio.")
    return(resultado())
  }
  on.exit(unlink(trava, recursive = TRUE), add = TRUE)
  registro <- file.path(controle, paste0(mes, ".rds"))
  usado <- if (file.exists(registro)) readRDS(registro) else 0
  stopifnot(is.numeric(usado), length(usado) == 1, is.finite(usado), usado >= 0)
  # Debitar antes da chamada. Uma falha ou interrupção não devolve caracteres.
  reservar <- function(n) {
    if (mes_atual() != mes || usado + n > limite) return(FALSE)
    temporario <- tempfile(tmpdir = controle)
    saveRDS(usado + n, temporario)
    if (!file.rename(temporario, registro)) stop("Falha ao registrar consumo ODS.")
    usado <<- usado + n
    TRUE
  }

  autenticado <- FALSE
  for (grupo in split(novos, ceiling(seq_along(novos) / 10))) {
    # Detectar em uma amostra e prever a tradução integral antes de iniciar.
    # Textos menores ainda podem caber no saldo restante.
    saldo <- limite - usado
    incluir <- logical(length(grupo))
    for (i in seq_along(grupo)) {
      tamanho <- nchar(grupo[i], type = "chars")
      custo <- min(300, tamanho) + tamanho
      if (custo <= saldo) {
        incluir[i] <- TRUE
        saldo <- saldo - custo
      }
    }
    lote <- grupo[incluir]
    if (!length(lote)) next
    if (!autenticado) {
      autenticar()
      autenticado <- TRUE
      dir.create(dirname(arquivo), recursive = TRUE, showWarnings = FALSE)
    }
    amostra <- substr(lote, 1, 300)
    if (!reservar(sum(nchar(amostra)))) break
    idioma <- tolower(trimws(detectar(amostra)$language))
    if (length(idioma) != length(lote) || anyNA(idioma) ||
        any(idioma %in% c("", "und"))) {
      stop("Idioma indeterminado em um lote de textos ODS.")
    }
    ingles <- lote
    outros <- !grepl("^en(-|$)", idioma)
    if (any(outros)) {
      if (!reservar(sum(nchar(lote[outros])))) break
      resposta <- traduzir(lote[outros], target = "en", format = "text")$translatedText
      if (length(resposta) != sum(outros) || anyNA(resposta) ||
          any(!nzchar(trimws(resposta)))) {
        stop("Tradução incompleta em um lote de textos ODS.")
      }
      ingles[outros] <- resposta
    }
    cache <- rbind(cache, data.frame(original = lote, idioma = idioma, ingles = ingles))
    saveRDS(cache, arquivo)
  }
  resultado()
}

ingles_local_ods <- function(textos) {
  if (Sys.info()[["sysname"]] == "Darwin" && file.exists("Scripts/idioma-ods.js")) {
    entrada <- tempfile(fileext = ".json")
    on.exit(unlink(entrada), add = TRUE)
    jsonlite::write_json(textos, entrada)
    resposta <- system2("/usr/bin/osascript",
                        c("-l", "JavaScript", "Scripts/idioma-ods.js", shQuote(entrada)),
                        stdout = TRUE)
    return(jsonlite::fromJSON(paste(resposta, collapse = "")))
  }
  if (requireNamespace("cld3", quietly = TRUE)) {
    return(cld3::detect_language(textos) %in% "en")
  }
  rep(FALSE, length(textos))
}

preparar_textos_ods <- function(textos, reconhecer = ingles_local_ods,
                                 traduzir = resumos_em_ingles_ods) {
  unicos <- unique(textos)
  ingles <- tryCatch(reconhecer(unicos), error = function(e) {
    warning("Detecção local indisponível: ", conditionMessage(e))
    rep(FALSE, length(unicos))
  })
  stopifnot(is.logical(ingles), length(ingles) == length(unicos), !anyNA(ingles))
  saida <- unicos
  if (any(!ingles)) saida[!ingles] <- traduzir(unicos[!ingles])
  saida[match(textos, unicos)]
}

classificar_ods <- function(resumos, preparar = preparar_textos_ods) {
  sem_doi <- is.na(resumos$DOI) | !nzchar(trimws(resumos$DOI))
  original <- resumos$resumo
  # Usar o título até que a consulta por DOI forneça um resumo válido.
  sem_resumo <- is.na(original) | !nzchar(trimws(original))
  if ("Título" %in% names(resumos)) {
    titulo <- as.character(resumos$Título)
    usar_titulo <- sem_resumo & !is.na(titulo) & nzchar(trimws(titulo))
    original[usar_titulo] <- titulo[usar_titulo]
    resumos$fonte[usar_titulo] <- "Título (Sucupira)"
  }
  analisar <- !is.na(original) & nzchar(trimws(original))
  resultado <- dplyr::case_when(
    analisar ~ "Nenhum ODS identificado",
    sem_doi ~ "Título indisponível",
    is.na(resumos$falha) ~ "Consulta pendente",
    resumos$falha ~ "Falha na consulta",
    TRUE ~ "Resumo indisponível"
  )
  if (any(analisar)) {
    indices <- which(analisar)
    textos <- preparar(unname(original[indices]))
    if (length(textos) != length(indices)) stop("Número incorreto de textos em inglês.")
    prontos <- !is.na(textos) & nzchar(trimws(textos))
    resultado[indices[!prontos]] <- "Tradução pendente"
    analisar[indices[!prontos]] <- FALSE
    indices <- indices[prontos]
  }
  if (any(analisar)) {
    # A versão 1.1.2 busca os dicionários no pacote anexado.
    library(text2sdg)
    # Os números de documento referem-se apenas ao vetor enviado ao text2sdg.
    hits <- text2sdg::detect_sdg(textos[prontos],
                                 synthetic = "equal", verbose = FALSE)
    por_documento <- split(hits$sdg, hits$document, drop = TRUE)
    for (doc in names(por_documento)) {
      numeros <- sort(unique(as.integer(sub("^SDG-", "", por_documento[[doc]]))))
      resultado[indices[as.integer(doc)]] <- paste("ODS", numeros, collapse = ", ")
    }
  }
  data.frame(id_producao = resumos$id_producao,
             DOI = resumos$DOI, Fonte = ifelse(is.na(resumos$fonte), "—", resumos$fonte),
             ODS = resultado, analisado = analisar)
}
