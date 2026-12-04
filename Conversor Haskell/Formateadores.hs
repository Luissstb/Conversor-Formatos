module Formateadores
  ( formatear
  , formatearConOpciones
  , formatearJSON
  , formatearCSV
  , formatearKV
  , formatearXML
  ) where

import Data.Char (toUpper)
import Data.List (intercalate)
import Numeric (showFFloat)
import Tipos

-- ============================================================================
-- INTERFAZ PÚBLICA OBLIGATORIA Y CON OPCIONES
-- ============================================================================

formatear :: String -> Documento -> String
formatear = formatearConOpciones opcionesPorDefecto

formatearConOpciones :: Opciones -> String -> Documento -> String
formatearConOpciones opts formato doc =
  case map toUpper formato of
    "JSON" -> formatearJSONCon opts doc
    "CSV"  -> formatearCSVCon  opts doc
    "KV"   -> formatearKVCon   opts doc
    "XML"  -> formatearXMLCon  opts doc
    otro   -> error ("Formato de salida no soportado: " ++ otro)

formatearJSON :: Documento -> String
formatearJSON = formatearJSONCon opcionesPorDefecto

formatearCSV :: Documento -> String
formatearCSV = formatearCSVCon opcionesPorDefecto

formatearKV :: Documento -> String
formatearKV = formatearKVCon opcionesPorDefecto

formatearXML :: Documento -> String
formatearXML = formatearXMLCon opcionesPorDefecto

-- ============================================================================
-- FORMATEO DE VALORES Y ALINEACIÓN DE CLAVES
-- ============================================================================

formatearValor :: Opciones -> Valor -> String
formatearValor opts (VString s)   = [optComilla opts] ++ s ++ [optComilla opts]
formatearValor _    (VInt n)      = show n
formatearValor _    (VBool True)  = "true"
formatearValor _    (VBool False) = "false"
formatearValor opts (VFloat d)    =
  case optDecimales opts of
    Nothing -> show d
    Just n  -> showFFloat (Just n) d ""

-- Extrae las claves del primer registro como orden canónico de columnas
clavesCanonicas :: Documento -> [String]
clavesCanonicas []    = []
clavesCanonicas (r:_) = map fst r

-- Busca una clave en un registro (garantiza orden consistente en CSV y KV)
buscarValor :: String -> Registro -> Valor
buscarValor k [] = error ("Clave '" ++ k ++ "' ausente en uno de los registros")
buscarValor k ((ck, cv):resto)
  | k == ck   = cv
  | otherwise = buscarValor k resto

-- ============================================================================
-- 1. FORMATEADOR JSON
-- ============================================================================

formatearJSONCon :: Opciones -> Documento -> String
formatearJSONCon _ [] = "[]\n"
formatearJSONCon opts doc
  | optCompacto opts =
      "[" ++ intercalate "," (map (fmtObjCompacto opts) doc) ++ "]\n"
  | otherwise =
      "[\n" ++ intercalate ",\n" (map (fmtObjBonito opts) doc) ++ "\n]\n"

fmtObjCompacto :: Opciones -> Registro -> String
fmtObjCompacto opts reg =
  "{" ++ intercalate "," (map (fmtParCompacto opts) reg) ++ "}"
  where
    q = [optComilla opts]
    fmtParCompacto o (k, v) = q ++ k ++ q ++ ":" ++ formatearValor o v

fmtObjBonito :: Opciones -> Registro -> String
fmtObjBonito opts reg =
  "  {\n" ++ intercalate ",\n" (map (fmtParBonito opts) reg) ++ "\n  }"
  where
    q = [optComilla opts]
    fmtParBonito o (k, v) = "    " ++ q ++ k ++ q ++ ": " ++ formatearValor o v

-- ============================================================================
-- 2. FORMATEADOR CSV
-- ============================================================================

formatearCSVCon :: Opciones -> Documento -> String
formatearCSVCon _ [] = ""
formatearCSVCon opts doc =
  let claves    = clavesCanonicas doc
      cabecera  = intercalate "," claves
      filas     = map (fmtFilaCSV opts claves) doc
  in unlines (cabecera : filas)

fmtFilaCSV :: Opciones -> [String] -> Registro -> String
fmtFilaCSV opts claves reg =
  intercalate "," [formatearValor opts (buscarValor k reg) | k <- claves]

-- ============================================================================
-- 3. FORMATEADOR KV (CLAVE-VALOR)
-- ============================================================================

formatearKVCon :: Opciones -> Documento -> String
formatearKVCon _ [] = ""
formatearKVCon opts doc =
  let claves  = clavesCanonicas doc
      bloques = map (fmtBloqueKV opts claves) doc
  in intercalate "\n\n" bloques ++ "\n"

fmtBloqueKV :: Opciones -> [String] -> Registro -> String
fmtBloqueKV opts claves reg =
  intercalate "\n" [k ++ "=" ++ formatearValor opts (buscarValor k reg) | k <- claves]

-- ============================================================================
-- 4. FORMATEADOR XML (4.º FORMATO - SUBIR NOTA)
-- ============================================================================

formatearXMLCon :: Opciones -> Documento -> String
formatearXMLCon _ [] = "<registros>\n</registros>\n"
formatearXMLCon opts doc =
  let claves = clavesCanonicas doc
      cuerpo = intercalate "\n" (map (fmtRegistroXML opts claves) doc)
  in "<registros>\n" ++ cuerpo ++ "\n</registros>\n"

fmtRegistroXML :: Opciones -> [String] -> Registro -> String
fmtRegistroXML opts claves reg =
  let campos = [ "    <" ++ k ++ ">" ++ formatearValor opts (buscarValor k reg) ++ "</" ++ k ++ ">"
               | k <- claves
               ]
  in "  <registro>\n" ++ intercalate "\n" campos ++ "\n  </registro>"
