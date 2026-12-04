module Main
  ( main
  , module Tipos
  , module Parseadores
  , module Formateadores
  ) where

import Data.Char (toUpper)
import Data.List (isPrefixOf)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (IOMode(..), hGetContents, hPutStr, hPutStrLn, hSetEncoding, stderr, utf8, withFile)
import Tipos
import Parseadores
import Formateadores

formatosValidos :: [String]
formatosValidos = ["JSON", "CSV", "KV", "XML"]

mostrarUso :: IO ()
mostrarUso = do
  hPutStrLn stderr "Uso: conversor <fichero-entrada> <formato-entrada> <formato-salida> <fichero-salida> [opciones]"
  hPutStrLn stderr "Formatos admitidos: JSON, CSV, KV, XML"
  hPutStrLn stderr "Opciones opcionales:"
  hPutStrLn stderr "  --comilla-simple    Usa comilla simple (') en lugar de comilla doble (\")"
  hPutStrLn stderr "  --decimales=N       Formatea números decimales con N cifras tras el punto"
  hPutStrLn stderr "  --compacto          Genera salida JSON compacta en una sola línea"

parsearOpciones :: [String] -> Either String Opciones
parsearOpciones = foldl aplicarFlag (Right opcionesPorDefecto)
  where
    aplicarFlag (Left err) _ = Left err
    aplicarFlag (Right opts) "--comilla-simple" =
      Right (opts { optComilla = '\'' })
    aplicarFlag (Right opts) "--compacto" =
      Right (opts { optCompacto = True })
    aplicarFlag (Right opts) flag
      | "--decimales=" `isPrefixOf` flag =
          let numStr = drop (length "--decimales=") flag
          in case reads numStr of
               [(n, "")] | n >= 0 -> Right (opts { optDecimales = Just n })
               _                  -> Left ("Valor inválido en opción: " ++ flag)
      | otherwise = Left ("Opción desconocida: " ++ flag)

leerFicheroUTF8 :: FilePath -> IO String
leerFicheroUTF8 ruta =
  withFile ruta ReadMode $ \h -> do
    hSetEncoding h utf8
    contenido <- hGetContents h
    length contenido `seq` return contenido

escribirFicheroUTF8 :: FilePath -> String -> IO ()
escribirFicheroUTF8 ruta contenido =
  withFile ruta WriteMode $ \h -> do
    hSetEncoding h utf8
    hPutStr h contenido

main :: IO ()
main = do
  args <- getArgs
  case args of
    (fichEntrada : fmtEntradaRaw : fmtSalidaRaw : fichSalida : flags) -> do
      let fmtIn  = map toUpper fmtEntradaRaw
          fmtOut = map toUpper fmtSalidaRaw
      if fmtIn `notElem` formatosValidos || fmtOut `notElem` formatosValidos
        then do
          hPutStrLn stderr "Error: formato no válido. Los formatos admitidos son JSON, CSV, KV y XML."
          mostrarUso
          exitFailure
        else case parsearOpciones flags of
          Left err -> do
            hPutStrLn stderr ("Error en parámetros opcionales: " ++ err)
            mostrarUso
            exitFailure
          Right opts -> do
            putStrLn "[1/5] Iniciando conversor de formatos..."
            putStrLn ("      Entrada: " ++ fichEntrada ++ " (" ++ fmtIn ++ ")")
            putStrLn ("      Salida:  " ++ fichSalida  ++ " (" ++ fmtOut ++ ")")

            putStrLn "[2/5] Leyendo fichero de entrada..."
            contenidoEntrada <- leerFicheroUTF8 fichEntrada

            putStrLn ("[3/5] Parseando contenido desde formato " ++ fmtIn ++ "...")
            let documento = parsearConOpciones opts fmtIn contenidoEntrada
            putStrLn ("      Registros cargados en representación interna: " ++ show (length documento))

            putStrLn ("[4/5] Transformando documento al formato " ++ fmtOut ++ "...")
            let salidaFormateada = formatearConOpciones opts fmtOut documento

            putStrLn ("[5/5] Guardando resultado en '" ++ fichSalida ++ "'...")
            escribirFicheroUTF8 fichSalida salidaFormateada
            putStrLn "Conversión completada correctamente."
    _ -> do
      mostrarUso
      exitFailure
