module Parseadores
  ( parsear
  , parsearConOpciones
  , parsearJSON
  , parsearCSV
  , parsearKV
  , parsearXML
  ) where

import Data.Char (isSpace, toUpper)
import Tipos

-- ============================================================================
-- INTERFAZ PÚBLICA OBLIGATORIA Y CON OPCIONES
-- ============================================================================

parsear :: String -> String -> Documento
parsear = parsearConOpciones opcionesPorDefecto

parsearConOpciones :: Opciones -> String -> String -> Documento
parsearConOpciones opts formato contenido =
  case map toUpper formato of
    "JSON" -> parsearJSONCon (optComilla opts) contenido
    "CSV"  -> parsearCSVCon  (optComilla opts) contenido
    "KV"   -> parsearKVCon   (optComilla opts) contenido
    "XML"  -> parsearXMLCon  (optComilla opts) contenido
    otro   -> error ("Formato de entrada no soportado: " ++ otro)

parsearJSON :: String -> Documento
parsearJSON = parsearJSONCon '"'

parsearCSV :: String -> Documento
parsearCSV = parsearCSVCon '"'

parsearKV :: String -> Documento
parsearKV = parsearKVCon '"'

parsearXML :: String -> Documento
parsearXML = parsearXMLCon '"'

-- ============================================================================
-- UTILIDADES RECURSIVAS COMUNES
-- ============================================================================

quitarBOM :: String -> String
quitarBOM ('\xFEFF':resto) = resto
quitarBOM s               = s

saltarEspacios :: String -> String
saltarEspacios [] = []
saltarEspacios (c:cs)
  | isSpace c = saltarEspacios cs
  | otherwise = c : cs

recortarEspacios :: String -> String
recortarEspacios s = quitarFinal (saltarEspacios s)
  where
    quitarFinal [] = []
    quitarFinal (c:cs) =
      let resto = quitarFinal cs
      in if null resto && isSpace c then [] else c : resto

leerEntreComillas :: Char -> String -> (String, String)
leerEntreComillas _ [] = error "Cadena sin comilla de cierre"
leerEntreComillas q (c:cs)
  | c == q    = ("", cs)
  | otherwise =
      let (acum, resto) = leerEntreComillas q cs
      in (c : acum, resto)

leerToken :: String -> (String, String)
leerToken [] = ([], [])
leerToken (c:cs)
  | c `elem` ",}]<\n\r" || isSpace c = ([], c : cs)
  | otherwise =
      let (tok, resto) = leerToken cs
      in (c : tok, resto)

contienePunto :: String -> Bool
contienePunto []       = False
contienePunto ('.':_)  = True
contienePunto (_:resto) = contienePunto resto

parsearValor :: Char -> String -> (Valor, String)
parsearValor q entrada =
  case saltarEspacios entrada of
    [] -> error "Se esperaba un valor pero se alcanzó el fin de fichero"
    (c:cs)
      | c == q ->
          let (str, resto) = leerEntreComillas q cs
          in (VString str, resto)
      | otherwise ->
          let (tok, resto) = leerToken (c:cs)
          in (interpretarPrimitivo tok, resto)

interpretarPrimitivo :: String -> Valor
interpretarPrimitivo "true"  = VBool True
interpretarPrimitivo "false" = VBool False
interpretarPrimitivo tok
  | contienePunto tok = VFloat (read tok)
  | otherwise         = VInt (read tok)

dividirLineas :: String -> [String]
dividirLineas [] = []
dividirLineas s  =
  let (linea, resto) = tomarLinea s
  in linea : dividirLineas resto
  where
    tomarLinea []             = ([], [])
    tomarLinea ('\r':'\n':cs) = ([], cs)
    tomarLinea ('\n':cs)      = ([], cs)
    tomarLinea ('\r':cs)      = ([], cs)
    tomarLinea (c:cs)         =
      let (l, r) = tomarLinea cs
      in (c : l, r)

-- ============================================================================
-- 1. PARSEADOR JSON SIMPLIFICADO (RECURSIVO)
-- ============================================================================

parsearJSONCon :: Char -> String -> Documento
parsearJSONCon q texto =
  case saltarEspacios (quitarBOM texto) of
    ('[':resto) -> parsearListaObjetos q resto
    _           -> error "JSON inválido: se esperaba '[' en la raíz"

parsearListaObjetos :: Char -> String -> Documento
parsearListaObjetos q s =
  case saltarEspacios s of
    []          -> []
    (']':_)     -> []
    (',':resto) -> parsearListaObjetos q resto
    ('{':resto) ->
      let (registro, trasObjeto) = parsearCamposJSON q resto
      in registro : parsearListaObjetos q trasObjeto
    (c:_)       -> error ("JSON inválido: carácter inesperado '" ++ [c] ++ "'")

parsearCamposJSON :: Char -> String -> (Registro, String)
parsearCamposJSON q s =
  case saltarEspacios s of
    []          -> ([], [])
    ('}':resto) -> ([], resto)
    (',':resto) -> parsearCamposJSON q resto
    (c:resto)
      | c == q ->
          let (clave, trasClave) = leerEntreComillas q resto
              trasDosPuntos      = consumirDosPuntos (saltarEspacios trasClave)
              (valor, trasValor) = parsearValor q trasDosPuntos
              (otros, finObjeto) = parsearCamposJSON q trasValor
          in ((clave, valor) : otros, finObjeto)
      | otherwise -> error ("JSON inválido: se esperaba clave entre comillas, encontrado '" ++ [c] ++ "'")

consumirDosPuntos :: String -> String
consumirDosPuntos (':':resto) = resto
consumirDosPuntos _           = error "JSON inválido: se esperaba ':' tras la clave"

-- ============================================================================
-- 2. PARSEADOR CSV SIMPLIFICADO (RECURSIVO)
-- ============================================================================

parsearCSVCon :: Char -> String -> Documento
parsearCSVCon q texto =
  case filtrarLineasNoVacias (dividirLineas (quitarBOM texto)) of
    []                -> []
    (cabecera:filas)  ->
      let claves = dividirClavesCSV cabecera
      in parsearFilasCSV q claves filas

filtrarLineasNoVacias :: [String] -> [String]
filtrarLineasNoVacias [] = []
filtrarLineasNoVacias (l:ls)
  | null (recortarEspacios l) = filtrarLineasNoVacias ls
  | otherwise                 = l : filtrarLineasNoVacias ls

dividirClavesCSV :: String -> [String]
dividirClavesCSV [] = []
dividirClavesCSV s  =
  let (clave, resto) = leerHastaComa s
  in recortarEspacios clave : continuarClaves resto
  where
    leerHastaComa []        = ([], [])
    leerHastaComa (',':cs)  = ([], cs)
    leerHastaComa (c:cs)    =
      let (k, r) = leerHastaComa cs
      in (c : k, r)
    continuarClaves [] = []
    continuarClaves r  = dividirClavesCSV r

parsearFilasCSV :: Char -> [String] -> [String] -> Documento
parsearFilasCSV _ _ [] = []
parsearFilasCSV q claves (fila:filas) =
  let valores  = parsearValoresFilaCSV q fila
      registro = emparejarCampos claves valores
  in registro : parsearFilasCSV q claves filas

parsearValoresFilaCSV :: Char -> String -> [Valor]
parsearValoresFilaCSV q s =
  case saltarEspacios s of
    [] -> []
    s1 ->
      let (val, resto) = parsearValor q s1
      in case saltarEspacios resto of
           (',':mas) -> val : parsearValoresFilaCSV q mas
           _         -> [val]

emparejarCampos :: [String] -> [Valor] -> Registro
emparejarCampos [] _          = []
emparejarCampos _ []          = []
emparejarCampos (k:ks) (v:vs) = (k, v) : emparejarCampos ks vs

-- ============================================================================
-- 3. PARSEADOR KV (CLAVE-VALOR) SIMPLIFICADO (RECURSIVO)
-- ============================================================================

parsearKVCon :: Char -> String -> Documento
parsearKVCon q texto =
  let lineas  = dividirLineas (quitarBOM texto)
      bloques = agruparBloquesKV lineas
  in parsearBloquesKV q bloques

agruparBloquesKV :: [String] -> [[String]]
agruparBloquesKV [] = []
agruparBloquesKV (l:ls)
  | null (recortarEspacios l) = agruparBloquesKV ls
  | otherwise =
      let (bloque, resto) = tomarHastaLineaBlanca (l:ls)
      in bloque : agruparBloquesKV resto

tomarHastaLineaBlanca :: [String] -> ([String], [String])
tomarHastaLineaBlanca [] = ([], [])
tomarHastaLineaBlanca (l:ls)
  | null (recortarEspacios l) = ([], ls)
  | otherwise =
      let (b, r) = tomarHastaLineaBlanca ls
      in (l : b, r)

parsearBloquesKV :: Char -> [[String]] -> Documento
parsearBloquesKV _ []     = []
parsearBloquesKV q (b:bs) = parsearUnBloqueKV q b : parsearBloquesKV q bs

parsearUnBloqueKV :: Char -> [String] -> Registro
parsearUnBloqueKV _ [] = []
parsearUnBloqueKV q (linea:resto) =
  let (clave, valorStr) = separarPorIgual linea
      (valor, _)        = parsearValor q valorStr
  in (recortarEspacios clave, valor) : parsearUnBloqueKV q resto

separarPorIgual :: String -> (String, String)
separarPorIgual []       = error "KV inválido: línea sin símbolo '='"
separarPorIgual ('=':cs) = ([], cs)
separarPorIgual (c:cs)   =
  let (k, v) = separarPorIgual cs
  in (c : k, v)

-- ============================================================================
-- 4. PARSEADOR XML SIMPLIFICADO (4.º FORMATO - SUBIR NOTA)
-- ============================================================================

parsearXMLCon :: Char -> String -> Documento
parsearXMLCon q texto =
  let limpio = saltarPrologoXML (saltarEspacios (quitarBOM texto))
      (etiquetaRaiz, trasRaiz) = leerEtiquetaApertura limpio
  in if etiquetaRaiz == "registros"
       then parsearRegistrosXML q trasRaiz
       else error "XML inválido: se esperaba etiqueta raíz <registros>"

saltarPrologoXML :: String -> String
saltarPrologoXML ('<':'?':resto) = saltarPrologoXML (saltarEspacios (avanzarHastaCierre resto))
  where
    avanzarHastaCierre []           = []
    avanzarHastaCierre ('?':'>':cs) = cs
    avanzarHastaCierre (_:cs)       = avanzarHastaCierre cs
saltarPrologoXML s = s

leerEtiquetaApertura :: String -> (String, String)
leerEtiquetaApertura s =
  case saltarEspacios s of
    ('<':resto) -> leerNombreEtiqueta resto
    _           -> error "XML inválido: se esperaba '<'"

leerNombreEtiqueta :: String -> (String, String)
leerNombreEtiqueta []       = error "XML inválido: etiqueta sin cerrar"
leerNombreEtiqueta ('>':cs) = ([], cs)
leerNombreEtiqueta (c:cs)   =
  let (nombre, resto) = leerNombreEtiqueta cs
  in (c : nombre, resto)

leerContenidoHastaCierre :: String -> (String, String)
leerContenidoHastaCierre []       = error "XML inválido: etiqueta de cierre no encontrada"
leerContenidoHastaCierre ('<':cs) = ([], '<' : cs)
leerContenidoHastaCierre (c:cs)   =
  let (contenido, resto) = leerContenidoHastaCierre cs
  in (c : contenido, resto)

parsearRegistrosXML :: Char -> String -> Documento
parsearRegistrosXML q s =
  let (etiqueta, trasEtiqueta) = leerEtiquetaApertura s
  in case etiqueta of
       "/registros" -> []
       "registro"   ->
         let (reg, trasReg) = parsearCamposXML q trasEtiqueta
         in reg : parsearRegistrosXML q trasReg
       otra         -> error ("XML inválido: etiqueta inesperada <" ++ otra ++ ">")

parsearCamposXML :: Char -> String -> (Registro, String)
parsearCamposXML q s =
  let (etiqueta, trasApertura) = leerEtiquetaApertura s
  in case etiqueta of
       "/registro" -> ([], trasApertura)
       clave ->
         let (textoVal, trasTexto) = leerContenidoHastaCierre trasApertura
             (etiquetaFin, resto)  = leerEtiquetaApertura trasTexto
         in if etiquetaFin == ('/' : clave)
              then
                let (valor, _)       = parsearValor q (recortarEspacios textoVal)
                    (masCampos, fin) = parsearCamposXML q resto
                in ((clave, valor) : masCampos, fin)
              else error ("XML inválido: se esperaba </" ++ clave ++ ">")
