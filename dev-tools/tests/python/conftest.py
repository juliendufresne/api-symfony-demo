import pathlib
import sys

# Make `bin/` importable regardless of where pytest is invoked from.
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / 'bin'))
