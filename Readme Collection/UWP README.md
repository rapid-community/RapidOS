# Removed UWP apps

Applies to RapidOS v1.4. Packages are removal targets when present; available apps differ between Windows builds.

## Core apps:
- **Clipchamp**
- **Disney+**
- **Yandex Music** (Russian regions)
- **Spotify**
- **Flipgrid**
- **Cortana**
- **Bing News**
- **Bing Weather**
- **Microsoft Family**
- **Quick Assist**
- **Get Started**
- **Microsoft Solitaire Collection**
- **People**
- **People Experience Host**
- **Skype**
- **To Do**
- **Mail and Calendar (Windows Communications Apps)**
- **Dev Home**
- **Feedback Hub**
- **3D Viewer**
- **Mixed Reality Portal**
- **Paint 3D**
- **Whiteboard**
- **Maps**
- **Parental Controls**
- **Power BI**
- **Power Automate** (and Power Automate Desktop)
- **Mail for Surface Hub**
- **Secure Assessment Browser**
- **Movies & TV**
- **Xbox Game Bar** (except AMD Dual-CCD processors with 3D-Cache)
- **Edge GameAssist** (removed with Game Bar outside the CPU exception)
- **Microsoft Advertising**

Game Bar is retained for 7900X3D, 7950X3D, 9900X3D, 9950X3D, 7945HX3D and 9955HX3D. Paint is separate from Paint 3D and is not on this removal list.

## Custom Features:

Custom Features selects the optional removal groups. Teams, OneDrive, Office apps and Your Phone are selected for removal by default; Edge removal is not selected.

- **Microsoft Edge**
- **Microsoft Teams**: selecting this option removes Teams packages and prevents Microsoft 365 Apps from installing Teams with Office. The legacy Windows Chat and Teams MSI auto-install settings apply with either choice. You can still install Teams manually.
- **OneDrive**: removal moves files from the current user's redirected Windows folders, such as Desktop and Documents, back to local folders. Other files stay in the OneDrive folder. If cloud files do not finish downloading in time, the playbook skips removal.
- **Office apps**: Office Hub, Excel, OneNote (UWP), PowerPoint, Word, new Outlook and Outlook PWA. The desktop Office suite is not uninstalled by this option.
- **Your Phone** and **CrossDevice**