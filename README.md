# Hollowroot

Hollowroot is a 2D roguelike platformer developed as a university Computer Science final project. Set in a miniature fantasy world inhabited by pixies, the game combines dungeon exploration, platforming, and character progression with procedurally generated environments.

## About the Project

The project explores the use of Procedural Content Generation (PCG) to create varied and traversable dungeon environments. Its main focus is the integration of terrain generation, movement-aware platform construction, and reachability validation to ensure that generated dungeons remain playable.

The game features a miniature ecosystem-inspired world, with environments based on hollow trees, mushrooms, and other natural formations.

## Gameplay

- Explore procedurally generated dungeons
- Navigate terrain using running, jumping, and dashing mechanics
- Collect resources and discover items
- Develop the character through skills, upgrades, and progression
- Encounter varied terrain formations and dungeon layouts

## Technologies

- **Godot Engine 4** – Game engine
- **GDScript** – Gameplay and procedural generation implementation
- **TileMapLayer** – Grid-based terrain rendering
- **CharacterBody2D** – Player movement and physics

## Algorithms

Hollowroot's dungeon generation system combines several procedural techniques:

- **Cellular Automata:** Generates organic and irregular terrain formations through iterative grid-based smoothing.
- **Procedural Platform Generation:** Constructs platforms and progression routes based on configurable parameters.
- **Movement Simulation:** Evaluates whether platform transitions are feasible using the player's movement capabilities.
- **Reachability Analysis:** Validates dungeon connectivity and ensures that the exit can be reached.
- **Terrain Geometry Generation:** Creates additional formations and structures while considering traversal constraints.

These techniques are integrated into a modular generation pipeline designed to balance environmental variation with gameplay accessibility.

## Academic Context

Hollowroot is a university Computer Science final project focused on procedural content generation in game development. It investigates how Cellular Automata, movement-constrained platform generation, and reachability validation can be combined to produce varied and traversable dungeons for a 2D roguelike platformer.