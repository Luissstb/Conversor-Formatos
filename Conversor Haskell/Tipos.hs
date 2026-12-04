module Tipos
  ( Valor(..)
  , Campo
  , Registro
  , Documento
  , Opciones(..)
  , opcionesPorDefecto
  ) where

data Valor
  = VString String
  | VInt Integer
  | VFloat Double
  | VBool Bool
  deriving (Show, Eq)

type Campo = (String, Valor)
type Registro = [Campo]
type Documento = [Registro]

data Opciones = Opciones
  { optComilla   :: Char        -- '"' por defecto, '\'' con --comilla-simple
  , optDecimales :: Maybe Int   -- Nothing por defecto, Just n con --decimales=n
  , optCompacto  :: Bool        -- False por defecto, True con --compacto
  } deriving (Show, Eq)

opcionesPorDefecto :: Opciones
opcionesPorDefecto = Opciones
  { optComilla   = '"'
  , optDecimales = Nothing
  , optCompacto  = False
  }
