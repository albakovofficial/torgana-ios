#!/bin/bash
# Все города приложения. Скачать области, сделать файлы. Запуск: bash all.sh папка_для_скачанного папка_результата
B=https://download.openstreetmap.fr/extracts/russia; P=$(dirname "$0")/pack.py; mkdir -p "$1" "$2"
one() { # область имя квадраты…
  f="$1/$(basename "$2").pbf"; [ -s "$f" ] || curl -sS --retry 3 -o "$f" "$B/$2-latest.osm.pbf"; python3 -I "$P" "$f" "$3/$4.citypack" "${@:5}"; }
run() { one "$D" "$1" "$O" "${@:2}"; }
D=$1; O=$2; export D O B P; export -f one run
cat <<'L' | xargs -P 4 -I{} bash -c 'run {}'
central_federal_district/moscow moscow 55.57,37.36,55.92,37.86 55.95,37.13,56.02,37.27
northwestern_federal_district/saint_petersburg spb 59.81,30.10,60.10,30.56
siberian_federal_district/novosibirsk_oblast novosibirsk 54.90,82.75,55.13,83.12
ural_federal_district/sverdlovsk_oblast ekaterinburg 56.73,60.47,56.93,60.74
volga_federal_district/tatarstan_republic kazan 55.70,48.95,55.87,49.27
volga_federal_district/nizhny_novgorod_oblast nizhny 56.21,43.80,56.38,44.10
ural_federal_district/chelyabinsk_oblast chelyabinsk 55.07,61.28,55.27,61.50
siberian_federal_district/krasnoyarsk_krai krasnoyarsk 55.95,92.68,56.10,93.08
volga_federal_district/samara_oblast samara 53.13,50.06,53.32,50.33
volga_federal_district/bashkortostan_republic ufa 54.67,55.87,54.86,56.13
southern_federal_district/rostov_oblast rostov 47.17,39.58,47.32,39.84
siberian_federal_district/omsk_oblast omsk 54.90,73.19,55.08,73.52
southern_federal_district/krasnodar_krai krasnodar 44.99,38.88,45.12,39.12 43.54,39.68,43.64,39.78
central_federal_district/voronezh_oblast voronezh 51.60,39.09,51.75,39.32
volga_federal_district/perm_krai perm 57.95,56.10,58.07,56.36
southern_federal_district/volgograd_oblast volgograd 48.63,44.38,48.84,44.62
north_caucasian_federal_district/chechen_republic grozny 43.27,45.61,43.37,45.78
north_caucasian_federal_district/dagestan_republic makhachkala 42.93,47.42,43.03,47.57
L
