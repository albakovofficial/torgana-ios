#!/bin/bash
# Слои страны для land.py. Запуск: bash land.sh папка — в ней уже лежат russia.pbf, water.zip, simp.zip, ne_10m_*.geojson (откуда — см. HANDOFF.md).
set -eu
cd "$1"
mkdir -p layers
take() { # имя вид_линии вид_площади геометрия ключи_в_свойствах фильтры…
  local n=$1 line=$2 area=$3 type=$4 keys=$5; shift 5
  if [ -s "layers/$n.jsonl" ]; then return; fi
  osmium tags-filter -O -o "layers/$n.pbf" russia.pbf "$@"
  echo "{\"attributes\":{},\"linear_tags\":$line,\"area_tags\":$area,\"include_tags\":[$keys]}" > "layers/$n.cfg"
  osmium export -O -c "layers/$n.cfg" -f geojsonseq --geometry-types="$type" -o "layers/$n.jsonl" "layers/$n.pbf"
  ls -la "layers/$n.jsonl"
}
take rails  true  false linestring '"railway"' w/railway=rail
take rivers true  false linestring '"name"' w/waterway=river
take water  false true  polygon '"natural"' a/natural=water
take wood   false true  polygon '"natural"' a/natural=wood a/landuse=forest
take places false false point '"place","name","name:ru","population"' n/place=city,town,village
take roads  true  false linestring '"highway"' w/highway=motorway,trunk,primary,secondary,tertiary,motorway_link,trunk_link,primary_link,residential,unclassified,living_street
