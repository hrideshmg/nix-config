import { Plugin } from "@opencode/plugin/tui"

export default Plugin.define({
  id: "nix-config.branch-status",
  setup(context) {
    const location = context.location ?? context.data.location.default()
    void context.data.location.vcs.sync(location)

    return context.ui.slot({
      append: "prompt.footer.status",
      render: () => {
        const directory = context.ui.format.path(location.directory)
        const branch = context.data.location.vcs.info(location)?.branch.current ?? "—"

        return <text>📁 {directory}  ⎇ {branch}</text>
      },
    })
  },
})
