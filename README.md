# devman

One persistent [Podman](https://podman.io) dev container per project, opened in VS Code with a single command.

```console
$ devman new my-app
```

This creates a project folder, starts a container for it, and opens VS Code attached to that container. Your code stays in a normal folder on the host, while the tools and packages you install stay in the container.

## Requirements

- Linux with Bash and GNU coreutils
- Podman, set up for rootless use
- VS Code with the `code` command on your `PATH`, and the [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension

Dev Containers uses Docker by default. To make it use Podman, add this to your VS Code settings:

```json
"dev.containers.dockerPath": "podman"
```

VS Code is only needed for `devman new` and `devman code`. The other commands work without it.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/imMadsen/devman/master/install.sh | bash
```

Run it as your normal user, without `sudo`. It installs `devman` in your home folder, checks the requirements above, and guides you through anything that is missing, including the VS Code setting. You can [read the script](install.sh) first.

To update, run the same command again.

The base image is built the first time it is needed. To build it yourself, or to rebuild it after an update, run `devman build`.

### Install from a clone

To work on `devman` itself, clone this repository and link the script into a folder on your `PATH`. From the repository folder:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/devman" ~/.local/bin/devman
```

Use a link rather than a copy: `devman` builds the base image from the `Containerfile` next to the script.

### Uninstall

```sh
rm -r ~/.local/bin/devman ~/.local/share/devman
```

This keeps your projects in `~/.devman`, as well as their containers and volumes.

## Usage

```sh
devman new my-app      # create a project and open it in VS Code
devman ls              # list projects and their container status
devman code my-app     # open an existing project in VS Code
devman sh my-app       # open a shell in its container
devman stop my-app     # stop the container and keep everything
```

You can leave out the project name when you are inside a project folder.

Project and snapshot names use lowercase letters, digits, `-` and `_`, and start with a letter or digit.

### Commands

| Command | Aliases | What it does |
| --- | --- | --- |
| `new [name] [--snapshot <snap>]` | `init`, `create` | Create a project and open it in VS Code |
| `ls` | `list`, `ps` | List projects, container status and snapshot |
| `code [name]` | `attach`, `open` | Open a project in VS Code |
| `sh [name]` | `ssh`, `shell`, `bash` | Open a shell in the container |
| `up [name]` | `start` | Create or start the container |
| `stop [name]` | `down` | Stop the container |
| `rm [name]` | `remove` | Remove the container |
| `nuke [name]` | | Remove the container and its home volume |
| `delete [name]` | | Remove everything, including project files |
| `snapshot create <snap> [name]` | `new`, `save` | Save a project's container as a snapshot |
| `snapshot ls` | `list`, `snapshots` | List snapshots |
| `snapshot rm <snap>` | `remove`, `delete` | Delete a snapshot |
| `build` | `rebuild` | Rebuild the base image |
| `help` | `-h`, `--help` | Show the built-in help |

### What gets removed

| | Installed system packages | Home folder | Project files |
| --- | --- | --- | --- |
| `stop` | kept | kept | kept |
| `rm` | **removed** | kept | kept |
| `nuke` | **removed** | **removed** | kept |
| `delete` | **removed** | **removed** | **removed** |

Only `delete` asks for confirmation. After `rm` or `nuke`, `devman up` creates a fresh container.

## How it works

Each project has:

- **A folder**, `~/.devman/projects/<name>`, mounted at `/workspace` in the container.
- **A container**, `dev-<name>`, which keeps system packages you install until you remove it.
- **A home volume**, `dev-<name>-home`, mounted at `/home/dev`. It holds shell history, dotfiles and the VS Code server, and survives `devman rm`.

You work as the user `dev`, who has passwordless `sudo`. Its user ID matches yours, so files created in `/workspace` belong to you on the host.

The base image is Debian trixie (slim) with Git, curl, sudo, an SSH client and a few basics. Install whatever else you need with `sudo apt-get update && sudo apt-get install <package>`.

## Snapshots

Use a snapshot to set up a container once and start new projects from it:

```sh
devman snapshot create node-setup my-app
devman new another-app --snapshot node-setup
```

A snapshot contains the system packages and the home folder, but not the project files.

> [!WARNING]
> The home folder is copied as is, including any SSH keys, tokens or shell history in it. Every project created from the snapshot gets a copy.

You can't delete a snapshot while a container still uses it. Remove those containers first with `devman rm`. Projects created from a deleted snapshot use the base image (or their own `Containerfile`) the next time their container is created.

## Custom image per project

To give a project its own image, add `.devman/Containerfile` to the project folder:

```dockerfile
FROM localhost/devman-base
RUN sudo apt-get update && sudo apt-get install -y nodejs npm
```

Run `devman build` first if the base image doesn't exist yet. If you start from a different image, create a user named `dev` with the `UID` build argument, as this repository's [`Containerfile`](Containerfile) does.

The file is only read when the container is created, so recreate the container to apply changes:

```sh
devman rm my-app
devman up my-app
```

The build context is the `.devman` folder, so `COPY` can only use files in there. A project created from a snapshot uses the snapshot and ignores this file.

## Configuration

| Variable | Default | Purpose |
| --- | --- | --- |
| `DEVMAN_HOME` | `~/.devman` | Where projects, snapshots and state are stored |
| `DEVMAN_PROJECTS` | `$DEVMAN_HOME/projects` | Where project folders are stored |
