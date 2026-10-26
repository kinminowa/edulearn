import 'package:flutter/material.dart';

// Whole-map renders and projected chapter landing places from the supplied
// q1-gamepreview.blend through q4-gamepreview.blend. Preview UI only.
const quarterPreviewAssets = <int, String>{
  1: 'assets/images/territory-map.png',
  2: 'assets/images/q2-whole-map-v002.png',
  3: 'assets/images/q3-themepark-whole-map-v001.png',
  4: 'assets/images/q4-themepark-whole-map-v001.png',
};

const quarterPreviewPoints = <int, List<Offset>>{
  1: [
    Offset(0.64296, 0.72955),
    Offset(0.70349, 0.58282),
    Offset(0.62359, 0.42302),
    Offset(0.45895, 0.49711),
    Offset(0.23620, 0.64239),
  ],
  2: [
    Offset(0.57548, 0.67869),
    Offset(0.71155, 0.53910),
    Offset(0.55792, 0.43770),
    Offset(0.29455, 0.43770),
    Offset(0.22212, 0.62601),
  ],
  3: [
    Offset(0.37211, 0.68401),
    Offset(0.18917, 0.62645),
    Offset(0.27841, 0.49928),
    Offset(0.45912, 0.40022),
    Offset(0.63091, 0.45778),
    Offset(0.72684, 0.53542),
    Offset(0.61752, 0.65724),
  ],
  4: [
    Offset(0.33381, 0.72384),
    Offset(0.15575, 0.59942),
    Offset(0.27521, 0.50340),
    Offset(0.43749, 0.40874),
    Offset(0.61781, 0.46960),
    Offset(0.72825, 0.55885),
    Offset(0.60879, 0.65757),
  ],
};
