module Main (main) where

import Control.Concurrent (forkIO, getNumCapabilities, newEmptyMVar, newMVar, putMVar, takeMVar, withMVar)
import Control.Monad (forM_)
import Data.Char (toLower, toUpper)
import Data.List (isPrefixOf)
import Data.Time.Clock (diffUTCTime, getCurrentTime)
import System.Directory (createDirectoryIfMissing, doesDirectoryExist, doesFileExist, listDirectory)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.FilePath ((</>), replaceExtension, takeExtension)
import System.IO (IOMode(..), hGetContents, hPutStr, hPutStrLn, hSetEncoding, stderr, utf8, withFile)
import Tipos
import Parseadores (parsearConOpciones)
import Formateadores (formatearConOpciones)

formatosValidos :: [String]
formatosValidos = ["JSON", "CSV", "KV", "XML"]

extensionDeFormato :: String -> String
extensionDeFormato fmt = '.' : map toLower fmt

mostrarUso :: IO ()
mostrarUso = do
  hPutStrLn stderr "Uso: conversor_paralelo <dir-entrada> <fmt-entrada> <fmt-salida> <dir-salida> [opciones]"
  hPutStrLn stderr "Opciones:"
  hPutStrLn stderr "  --secuencial        Ejecuta el lote en un único hilo (para comparativa)"
  hPutStrLn stderr "  --comilla-simple    Usa comilla simple (')"
  hPutStrLn stderr "  --decimales=N       Fija N decimales en coma flotante"
  hPutStrLn stderr "  --compacto          Genera JSON compacto"

parsearFlags :: [String] -> Either String (Bool, Opciones)
parsearFlags = foldl paso (Right (False, opcionesPorDefecto))
  where
    paso (Left err) _ = Left err
    paso (Right (_, opts)) "--secuencial"     = Right (True, opts)
    paso (Right (seqM, opts)) "--comilla-simple" = Right (seqM, opts { optComilla = '\'' })
    paso (Right (seqM, opts)) "--compacto"       = Right (seqM, opts { optCompacto = True })
    paso (Right (seqM, opts)) flag
      | "--decimales=" `isPrefixOf` flag =
          let numStr = drop (length "--decimales=") flag
          in case reads numStr of
               [(n, "")] | n >= 0 -> Right (seqM, opts { optDecimales = Just n })
               _                  -> Left ("Valor inválido en opción: " ++ flag)
      | otherwise = Left ("Opción desconocida: " ++ flag)

procesarUnFichero :: Opciones -> String -> String -> FilePath -> FilePath -> IO Int
procesarUnFichero opts fmtIn fmtOut rutaIn rutaOut = do
  contenido <- withFile rutaIn ReadMode $ \h -> do
    hSetEncoding h utf8
    c <- hGetContents h
    length c `seq` return c
  let doc    = parsearConOpciones opts fmtIn contenido
      salida = formatearConOpciones opts fmtOut doc
  withFile rutaOut WriteMode $ \h -> do
    hSetEncoding h utf8
    hPutStr h salida
  return (length doc)

main :: IO ()
main = do
  args <- getArgs
  case args of
    (dirIn : fmtInRaw : fmtOutRaw : dirOut : flags) -> do
      let fmtIn  = map toUpper fmtInRaw
          fmtOut = map toUpper fmtOutRaw
      existeDir <- doesDirectoryExist dirIn
      if not existeDir
        then do
          hPutStrLn stderr ("Error: el directorio de entrada no existe: " ++ dirIn)
          exitFailure
        else if fmtIn `notElem` formatosValidos || fmtOut `notElem` formatosValidos
          then do
            hPutStrLn stderr "Error: formato no válido (use JSON, CSV, KV o XML)."
            exitFailure
          else case parsearFlags flags of
            Left err -> do
              hPutStrLn stderr ("Error: " ++ err)
              mostrarUso
              exitFailure
            Right (modoSecuencial, opts) -> do
              createDirectoryIfMissing True dirOut
              entradas <- listDirectory dirIn
              let extIn  = extensionDeFormato fmtIn
                  extOut = extensionDeFormato fmtOut
              ficheros <- filterM (\f -> do
                let ruta = dirIn </> f
                esFich <- doesFileExist ruta
                return (esFich && map toLower (takeExtension f) == extIn)) entradas

              nucleos <- getNumCapabilities
              putStrLn ("Procesando lote de " ++ show (length ficheros) ++ " ficheros (" ++ fmtIn ++ " -> " ++ fmtOut ++ ")")
              putStrLn ("Modo de ejecución: " ++ if modoSecuencial then "SECUENCIAL (1 hilo)" else "PARALELO (" ++ show nucleos ++ " hilos)")

              tInicio <- getCurrentTime
              lockConsola <- newMVar ()

              if modoSecuencial
                then forM_ ficheros $ \nombre -> do
                  let rIn  = dirIn </> nombre
                      rOut = dirOut </> replaceExtension nombre extOut
                  n <- procesarUnFichero opts fmtIn fmtOut rIn rOut
                  putStrLn ("  [OK] " ++ nombre ++ " (" ++ show n ++ " registros)")
                else do
                  -- Pool concurrente limitado al número de núcleos reales disponibles
                  semaforo <- newMVar nucleos
                  finVars  <- mapM (\nombre -> do
                    done <- newEmptyMVar
                    let rIn  = dirIn </> nombre
                        rOut = dirOut </> replaceExtension nombre extOut
                    _ <- forkIO $ do
                      adquirir semaforo
                      n <- procesarUnFichero opts fmtIn fmtOut rIn rOut
                      withMVar lockConsola $ \_ ->
                        putStrLn ("  [OK] " ++ nombre ++ " (" ++ show n ++ " registros)")
                      liberar semaforo
                      putMVar done ()
                    return done) ficheros
                  mapM_ takeMVar finVars

              tFin <- getCurrentTime
              let elapsed = realToFrac (diffUTCTime tFin tInicio) :: Double
              putStrLn ("Lote completado en " ++ show elapsed ++ " segundos.")
    _ -> do
      mostrarUso
      exitFailure
  where
    filterM _ [] = return []
    filterM p (x:xs) = do
      ok <- p x
      resto <- filterM p xs
      return (if ok then x : resto else resto)

    adquirir sem = do
      disponibles <- takeMVar sem
      if disponibles > 0
        then putMVar sem (disponibles - 1)
        else do
          putMVar sem 0
          adquirir sem

    liberar sem = do
      disponibles <- takeMVar sem
      putMVar sem (disponibles + 1)
