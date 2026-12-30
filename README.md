# EDuke32 PS4 & PS5 port
Port of [EDuke32](https://www.eduke32.com), an engine for Duke Nukem 3D, for
jailbroken PS4s and PS5s.

## Building
With Clang, LLD and LLVM 21, and the LibreSCE SDK and its libraries, which are in
the [releases of pacbrew](https://github.com/libre-sce-dev/pacbrew/releases):
```sh
export LIBRE_SCE_SDK=/opt/libre-sce-sdk
./build.sh ps4
./build.sh ps5
```
This fetches EDuke32, downloads the game data of the Duke Nukem 3D shareware, and
makes `eduke32-ps4.pkg` or `eduke32-ps5.pkg`. Set `EDUKE32_VER` to build another
EDuke32 tag, branch or commit.

EDuke32's code is built without changes. What the consoles need is in
`sce_main.cpp`, which starts the game, and `sce_path.c`, which makes relative paths
absolute, as the kernel does not let packages use others.

## Game data
The package has the first episode, from the shareware. The full game can be
installed as add-on content, made from your own `duke3d.grp`. Put it in `data/`,
with its name in lowercase, and run:
```sh
./build-fullgame.sh ps4
```
Use `ps5` for the PS5. To add more files, such as `duke.rts`, list them in
`fullgame.gp4` or `fullgame.gp5`.

## High resolution pack and soundtrack
Two more packages can be installed as add-on content, with the shareware or with
the full game:

| Add-on               | Script                | Download |
|----------------------|-----------------------|----------|
| High Resolution Pack | `build-hdpack.sh`     | 890 MiB  |
| SC-55 soundtrack     | `build-soundtrack.sh` | 150 MiB  |

```sh
./build-hdpack.sh ps4
./build-soundtrack.sh ps4
```
Each script downloads its pack to `data/`, and makes a pkg next to it. The High
Resolution Pack is set up for the Polymost renderer. The first time that a level is
loaded with it takes a lot longer, as its textures are compressed and cached.

## Files
The config, the savegames and the log are in the title's download data,
`/download0/.config/eduke32/` in the game's sandbox. The game looks for game data
there too. The shareware is not used if there is a `duke3d.grp` in that folder or in
the add-on content.

## Controls
These are EDuke32's own, but for the touch pad's button, which is set in
`eduke32.cfg`. They can be changed in the game's menu.

| Button          | Action                   |
|-----------------|--------------------------|
| Sticks          | Move and look            |
| R2              | Fire                     |
| R1              | Alternate fire           |
| L2              | Jump                     |
| L1              | Crouch                   |
| R3              | Crouch on/off            |
| L3              | Run                      |
| Cross           | Open, use                |
| Square, circle  | Use the inventory item   |
| Triangle        | Quick kick               |
| D-pad up/down   | Previous/next weapon     |
| D-pad left/right| Previous/next item       |
| Touch pad       | Map                      |
| OPTIONS         | Menu                     |

## Notes
- Graphics are OpenGL with Mesa (zink on RADV), in 1080p on the PS4 and 4K on the
  PS5. EDuke32's Polymost renderer is the default. Polymer and the classic software
  renderer are built in too.
- EDuke32's startup window, for choosing between games, is not built in.

## License
The files here are under the same license as EDuke32, the GNU General Public License
version 2, see [LICENSE](LICENSE). The engine it is based on, Build, has a license of
its own, `buildlic.txt` in the package. The game data that the build script downloads
is not part of this repository, and is under its own license.
