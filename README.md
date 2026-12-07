<h1 align="center">
  <sub><sup><a href="https://github.com/rapid-community/RapidOS"><img src="https://github.com/rapid-community/.github/blob/main/profile/logo.png" alt="RapidOS logo" width="65"/></a></sup></sub><br>
  RapidOS
</h1>
<p align="center">Turning dreams into reality</p>

*RapidOS is an open-source project built to make Windows work the way it should. It gives you a faster, cleaner system where you're actually in charge.*

## Why RapidOS?

RapidOS configures Windows without shipping a modified ISO. You get cleaner defaults out of the box and choose extra software or interface presets during installation.

#### <img src=".github/assets/icons/privacy.svg" width="21" height="16" align="absmiddle"/> Privacy first
RapidOS locks down telemetry tasks and background diagnostics, disables the advertising ID, and turns off Windows suggestions.

#### <img src=".github/assets/icons/performance.svg" width="21" height="16" align="absmiddle"/> Better performance
RapidOS removes bundled bloatware and tunes service, power, and scheduling defaults. No gaming miracles, just faster daily use.

#### <img src=".github/assets/icons/interface.svg" width="21" height="16" align="absmiddle"/> Clean and simple
Explorer, Start, and taskbar clutter get stripped away. RapidOS keeps it simple and easy to use for anyone who likes things clean.

#### <img src=".github/assets/icons/community.svg" width="21" height="16" align="absmiddle"/> Join the community
Join [Rapid Community](https://discord.rapid-community.ru) to share ideas, suggest improvements, or chat with other users.

#### <img src=".github/assets/icons/support.svg" width="21" height="16" align="absmiddle"/> Support when you need it
Ask installation questions on Discord or report reproducible bugs in [GitHub Issues](https://github.com/rapid-community/RapidOS/issues).

*RapidOS makes Windows faster and more private while keeping things simple.*

## <img src=".github/assets/icons/sliders.svg" width="29" height="24" align="absmiddle"/> System changes

RapidOS becomes part of your Windows installation. The included RapidOS Toolbox lets you change individual settings or restore specific defaults; removing the playbook completely requires reinstalling Windows.

>[!Tip]
>
>If you want to customize the configuration for personal use, edit the playbook sources and package it yourself using the instructions below.

Source details:

- [What's removed from UWP apps](https://github.com/rapid-community/RapidOS/blob/main/Readme%20Collection/UWP%20README.md): list of packages removed by the playbook
- [Service adjustments](https://github.com/rapid-community/RapidOS/blob/main/Readme%20Collection/Services%20README.md): services changed, disabled, or blocked

## <img src=".github/assets/icons/code.svg" width="29" height="24" align="absmiddle"/> Open-source and safe

All playbook scripts and configuration files are public, alongside **AME Beta** itself:

- [Check the AME Beta codebase](https://github.com/Ameliorated-LLC/trusted-uninstaller-cli/tree/public/TrustedUninstaller.CLI)
- [Check out RapidOS code](https://github.com/rapid-community/RapidOS/tree/main/RapidOS%20Sources)

## <img src=".github/assets/icons/download.svg" width="29" height="24" align="absmiddle"/> How to get started

Download **AME Beta** and `RapidOS.apbx` from [Releases](https://github.com/rapid-community/RapidOS/releases), disable or uninstall third-party antivirus software before running the playbook, and follow the [RapidOS documentation](https://rapid-community.ru/docs).

---

### <img src=".github/assets/icons/monitor.svg" width="24" height="20" align="absmiddle"/> Supported Windows builds

>[!Tip]
>
>Pro is recommended. Windows Home editions are not officially supported, and Windows 11 is preferred on hardware that meets Microsoft's system requirements.

- **Windows 10 22H2 - `19045`**
- **Windows 11 22H2 - `22621`**
- **Windows 11 23H2 - `22631`**
- **Windows 11 24H2 - `26100`**
- **Windows 11 25H2 - `26200`**
- **Windows 11 26H2 - `26300`**

Any other build is not officially supported by RapidOS.

---

### <img src=".github/assets/icons/book.svg" width="24" height="20" align="absmiddle"/> Documentation

In the [RapidOS documentation](https://rapid-community.ru/docs), you'll find a guide for installing Windows and RapidOS:

1. **Installing Windows**:
   - Downloading an official image (Media Creation Tool, MAS, or UUP dump).
   - Making a bootable USB drive with **Rufus** or **Ventoy**.
   - Windows setup, OOBE account setup, and installing drivers.

2. **Installing RapidOS**:
   - Preparing the system before installation.
   - Downloading and running AME Beta.
   - Installer options, playbook stages, and post-install Toolbox settings.

The guide is straightforward. Follow it step by step and you won't miss anything. Getting your system set up shouldn't be a chore.

## <img src=".github/assets/icons/package.svg" width="29" height="24" align="absmiddle"/> Want to deploy?

Read the [official Ameliorated documentation](https://docs.amelabs.net/) to see how playbooks work.

`.apbx` playbooks are `7z` archives encrypted with the password `malte`. RapidOS combines `.yml` AME Beta configuration files with `.ps1` and `.bat` scripts.

In most `.yml` files, you can adjust RapidOS's changes. For example, `Core/Debloat/AppX.yml` controls which apps are removed, and `custom.yml` lets you disable stages by commenting them out with `#`.

Text editors for working on playbook sources:

<a href="https://www.sublimetext.com"><img alt="Sublime Text" src="https://img.shields.io/badge/sublime_text-%23575757.svg?style=for-the-badge&logo=sublime-text&logoColor=important"></a>
<a href="https://notepad-plus-plus.org"><img alt="Notepad++" src="https://img.shields.io/badge/Notepad++-90E59A.svg?style=for-the-badge&logo=notepad%2b%2b&logoColor=black"></a>
<a href="https://code.visualstudio.com"><img alt="Visual Studio Code" src="https://img.shields.io/badge/Visual%20Studio%20Code-0078d7.svg?style=for-the-badge&logo=visual-studio-code&logoColor=white"></a>

## How to contact us

Have a question, found a bug, or want to share an idea? You can find us here:

- [Discord](https://discord.rapid-community.ru) - ask questions and talk with the community
- [X.com](https://x.com/community_rapid) - release notes and announcements
- [Telegram](https://telegram.rapid-community.ru) - project news, discussions, and docs updates

Don't hesitate to drop by if you need a hand.

## <img src=".github/assets/icons/scale.svg" width="29" height="24" align="absmiddle"/> License

RapidOS is licensed under the [GNU Affero General Public License v3.0](https://github.com/rapid-community/RapidOS/blob/main/LICENSE).

>[!Warning]
>
>Except for source code licensed under **AGPLv3**, the **RapidOS** name is reserved for official releases and may not be used for derivative playbooks or unofficial builds.

## Support us

Star the repository at the top right or join the [stargazers](https://github.com/rapid-community/RapidOS/stargazers).

<a href="https://github.com/rapid-community/RapidOS/stargazers">
  <img src="https://api.star-history.com/svg?repos=rapid-community/RapidOS&type=Date"/>
</a>