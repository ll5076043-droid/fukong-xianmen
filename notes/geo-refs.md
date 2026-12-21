# Map / mainland geography references (2026-12-21, owner asked to reference code-made games on GitHub)
Owner ask: bigger 九州 map (scenes/map.gd, SIZE 220) + land under the floating isles (core/mainland.gd) should use the map's real geography. Asked owner: real China DEM vs current fictional 九州 (question 2026-12-21 21:16).
Candidates (algorithms to port into GDScript bake tools, no code copied unless licence allows):
- redblobgames/mapgen4 (Apache-2.0): elevation from painted constraints + wind/rain rain-shadow, rivers by flow accumulation on dual mesh, biome colour map.
- fabio-t/terrain-generator (Apache-2.0, Rust): island falloff + particle hydraulic erosion + water routing so rivers follow eroded valleys, lakes from depressions, basin breaching.
- Mindwerks/worldengine (MIT, Python): plates, rain shadow, erosion, biomes.
- Guy-Shalev/terrain-generator (MIT, Python): plates -> relief -> erosion -> rivers -> climate -> biomes -> trees pipeline.
- baturinsky/worldgen: simple stream erosion + sediment fill (easy to port).
- TokisanGames/Terrain3D (MIT, Godot 4 GDExtension): large terrain with LOD/clipmap; would need Android build of the extension (risk).
- Azgaar Fantasy-Map-Generator (licence "Other", check before use): heightmap templates, rivers, states.
Real-data option: public DEM (e.g. NOAA ETOPO 2022, public domain) for China.
