"""Builds WheelRoutesCycle.json from a downloaded copy of OpenFreeMap's Liberty style.

Usage: python3 -I build_cycle_style.py <liberty.json> <out.json>
"""
import json
import sys

CYCLE_BLUE = "#0B5FD9"
FRIENDLY_BLUE = "#7FB2F0"
MUTED_GREY = "#BDBDBD"
OPENMAPTILES_URL = "https://tiles.openfreemap.org/planet"

LINES = ["match", ["geometry-type"], ["LineString", "MultiLineString"], True, False]
IS_PATH = ["==", ["get", "class"], "path"]
IS_CYCLEWAY = ["any", ["==", ["get", "subclass"], "cycleway"], ["==", ["get", "bicycle"], "designated"]]


def width(stops):
    expr = ["interpolate", ["exponential", 1.2], ["zoom"]]
    for zoom, value in stops:
        expr += [zoom, value]
    return expr


def line_layer(layer_id, line_filter, color, minzoom, widths, dash=None):
    paint = {"line-color": color, "line-width": width(widths)}
    if dash:
        paint["line-dasharray"] = dash
    return {
        "id": layer_id,
        "type": "line",
        "source": "openmaptiles",
        "source-layer": "transportation",
        "minzoom": minzoom,
        "filter": ["all", LINES] + line_filter,
        "layout": {"line-cap": "round", "line-join": "round"},
        "paint": paint,
    }


CYCLEWAY_WIDTHS = [(12, 1.5), (14, 2.5), (18, 4)]

CYCLE_LINE_LAYERS = [
    line_layer("wr-bike-friendly-path",
               [IS_PATH, ["match", ["get", "bicycle"], ["yes", "permissive"], True, False],
                ["!=", ["get", "subclass"], "cycleway"]],
               FRIENDLY_BLUE, 13, [(13, 1), (18, 3)]),
    line_layer("wr-cycleway", [IS_PATH, IS_CYCLEWAY], CYCLE_BLUE, 12, CYCLEWAY_WIDTHS),
    # Drawn over wr-cycleway: the white gaps make unpaved cycleways read as dashed.
    line_layer("wr-cycleway-unpaved",
               [IS_PATH, IS_CYCLEWAY, ["==", ["get", "surface"], "unpaved"]],
               "#FFFFFF", 12, [(12, 0.75), (14, 1.25), (18, 2)], dash=[2, 2]),
    line_layer("wr-no-bikes", [["==", ["get", "bicycle"], "no"]],
               MUTED_GREY, 13, [(13, 0.75), (18, 2)], dash=[1, 2]),
]


def bike_poi_layer(text_font):
    return {
        "id": "wr-bike-poi",
        "type": "symbol",
        "source": "openmaptiles",
        "source-layer": "poi",
        "minzoom": 15,
        "filter": ["match", ["get", "class"], ["bicycle", "bicycle_rental"], True, False],
        "layout": {
            "icon-image": ["get", "class"],
            "text-field": ["coalesce", ["get", "name_en"], ["get", "name"]],
            "text-font": text_font,
            "text-size": 11,
            "text-anchor": "top",
            "text-offset": [0, 0.8],
            "text-optional": True,
        },
        "paint": {"text-color": CYCLE_BLUE, "text-halo-color": "#FFFFFF", "text-halo-width": 1},
    }


BIKE_PARKING_LAYER = {
    "id": "wr-bike-parking",
    "type": "circle",
    "source": "openmaptiles",
    "source-layer": "poi",
    "minzoom": 17,
    "filter": ["==", ["get", "class"], "bicycle_parking"],
    "paint": {
        "circle-radius": 3,
        "circle-color": CYCLE_BLUE,
        "circle-stroke-color": "#FFFFFF",
        "circle-stroke-width": 1,
    },
}


def is_motorway_fill(layer):
    """Liberty's motorway line layers (not their casings), matched by a class == motorway filter."""
    return (layer["type"] == "line"
            and "casing" not in layer["id"]
            and ["==", ["get", "class"], "motorway"] in (layer.get("filter") or []))


def main(src, dst):
    style = json.load(open(src))
    style["name"] = "Wheel Routes Cycle"
    # OpenFreeMap sometimes points its hosted Liberty at a failover endpoint (seen 2026-11-29:
    # "backup_planet"). The bundled copy always uses the primary one.
    style["sources"]["openmaptiles"]["url"] = OPENMAPTILES_URL
    layers = style["layers"]

    for layer in layers:
        if is_motorway_fill(layer):
            layer.setdefault("paint", {})["line-color"] = MUTED_GREY

    # Just above the last road/bridge line, so cycleways on bridges stay visible, but still below
    # Liberty's buildings (lines drawn after its 3D extrusion layer paint across building faces on
    # a pitched camera) and every text label.
    last_road_line = max(i for i, layer in enumerate(layers)
                         if layer["type"] == "line" and layer.get("source-layer") == "transportation")
    layers[last_road_line + 1:last_road_line + 1] = CYCLE_LINE_LAYERS

    poi_font = next(layer["layout"]["text-font"] for layer in layers
                    if layer.get("source-layer") == "poi" and "text-font" in layer.get("layout", {}))
    layers += [bike_poi_layer(poi_font), BIKE_PARKING_LAYER]

    with open(dst, "w") as out:
        json.dump(style, out, indent=2, ensure_ascii=False)
        out.write("\n")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
