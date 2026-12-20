GOS native desktop release 2026-12-18
GOS Settings center added to final desktop build.

USB persistence boot support enabled.
GOS installer preparation assistant added; read-only disk inventory; installation remains disabled pending Windows dual-boot safety validation.

GOS installer diagnostics improved: read-only partition inventory, unallocated-space scan, Windows and EFI detection.

Experimental GOS UEFI no-USB bootloader bundled in ISO; Windows boot setup script gated by checks and explicit confirmation.

GOS UEFI ISO bootloader and guarded Windows install/rollback scripts updated; rebuild with corrected ISO verification.

GOS Beta 1.0 branding pass: GOS hostname, OS release identity, live session username and Debian installer shortcut cleanup.

GOS Update beta: refreshed graphical updater, clarified Live-session limitations, safer APT package updates without automatic removals. Package updates only; no GOS release channel yet.

GOS Update channel: GitHub release feed for GOS component bundles; GUI separates GOS updates from Debian package updates.

GOS Update channel client and graphical updater integration finalized for beta testing.

GOS Update privilege handling finalized for installed systems.
GOS visual refresh: greeter GTK sombre, thème applications et menu Démarrer avec recherche.

GOS Platinum browser integration: renamed browser launcher, added dedicated Platinum command using Firefox ESR for full URL navigation.

GOS Platinium browser branding correction: consistent Platinium launcher, desktop shortcut and documentation.

GOS Platinium launcher path finalized: build from the complete corrected browser integration.

GOS Platinium build fix: generate executable browser launcher in chroot hook before ISO assembly.

GOS visual correction: radial navy wallpaper, desktop heading and clickable Start menu entries.

GOS desktop startup fix: replace XFCE desktop/panel and persist startup errors.

GOS safe desktop fallback: keep XFCE until GOS window is confirmed visible.

Fix GTK CSS parser: replace unsupported 8-digit hex alpha colors with rgba().

Fix remaining GTK CSS invalid alpha hex values on taskbar buttons.

Fix GOS desktop input: use interactive normal window hint and keep below application windows.

GOS desktop input responsiveness fix: remove recursive configure-event repositioning loop.

GOS installer: launch Calamares from the GOS desktop with explicit partition-choice warning and no preselected disk operation.

GOS Setup Windows bootstrapper: build EXE, download and verify split ISO assets, UEFI compatibility checks, safe Windows boot entry and rollback UI.

Final GOS Setup build: include the Windows bootstrapper, Calamares GOS branding, safe partition choice, Windows boot detection, and PolicyKit authentication agent.

GOS Setup reliability fix: correct elevation relaunch for compiled EXE and show fatal errors with a local diagnostic log.

Persistent installer launcher update: 47698cf2d6e07eac2dd848a9b5ee43c8490f88c9
