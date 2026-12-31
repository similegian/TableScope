"""Writes an OpenEdge schema with many empty tables: python make-schema.py 800"""
import sys

count = int(sys.argv[1])
with open(f"load{count}.df", "w") as file:
    for number in range(1, count + 1):
        table = f"table{number:04d}"
        file.write(f'''ADD TABLE "{table}"
  AREA "Schema Area"
  DUMP-NAME "t{number:04d}"

ADD FIELD "name" OF "{table}" AS character
  FORMAT "x(20)"
  INITIAL ""
  ORDER 10

ADD INDEX "name" ON "{table}"
  AREA "Schema Area"
  PRIMARY
  INDEX-FIELD "name" ASCENDING

''')
