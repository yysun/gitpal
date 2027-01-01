// Recommendations use local refs only. A merged tip says nothing about edits in another worktree.
export function reminders(repo, run, branch, tips, base, prunable) {
  const { working, operation, tracking, destination, trees } = repo
  const items = []
  // Protect work and unblock Git first. Within each tier, prefer issues outside
  // the current view over things already visible in History or Changes.
  const priority = {
    conflicts: 100, operation: 95, detached: 90,
    diverged: 80, mergedTree: 75, missingTree: 70, gone: 65, push: 60, publish: 55
  }
  const add = (kind, title, detail, action = '', path = '') => items.push({ kind, title, detail, action, path })
  const current = tips.get(branch)
  const conflicts = working.filter(([, code]) => code.includes('U') || ['AA', 'DD'].includes(code))
  if (conflicts.length) {
    add('conflicts', 'Resolve conflicts', conflicts.length + ' unresolved Git entries', 'Changes')
  } else if (operation) {
    const name = operation === 'pick' ? 'cherry-pick or revert' : operation
    add('operation', 'Finish the ' + name, 'Review your changes before continuing or aborting.', 'Changes')
  }
  if (!operation && branch === 'HEAD (no branch)') {
    add('detached', 'Detached HEAD', 'Create a branch to keep any new commits before switching away.', 'History')
  }
  if (!operation && !conflicts.length && destination && tracking) {
    const { ahead, behind } = tracking
    const target = destination.remote + '/' + destination.ref.slice('refs/heads/'.length)
    const count = n => n + (n === 1 ? ' commit' : ' commits')
    if (ahead && behind) add('diverged', branch + ' has diverged', ahead + ' ahead and ' + behind + ' behind ' + target, 'Sync…')
    else if (ahead) add('push', 'Push ' + count(ahead), branch + ' → ' + target, 'Push')
  }

  base ||= ['main', 'master'].find(name => tips.has(name))
  const trunk = tips.get(base)
  const merged = new Set()
  if (trunk && tips.size > 1) {
    // Use the complete graph, even when the History view is truncated.
    try {
      for (const name of run('for-each-ref', '--merged=' + trunk.oid, '--format=%(refname:strip=2)', 'refs/heads/').split('\n'))
        merged.add(name)
    } catch { /* An incomplete graph should not prevent opening the repository. */ }
  }
  if (current && !current.upstream && repo.hasRemote && (branch === base || !merged.has(branch)) && !operation)
    add('publish', 'No upstream for ' + branch, 'Publish this branch or set its upstream if you want to sync it.')
  if (prunable) add('missingTree', 'Review missing worktrees', 'Preview stale registrations with git worktree prune --dry-run.')
  const holders = new Map(trees.map(tree => [tree.branch, tree]))
  for (const [name, tip] of tips) {
    const tree = holders.get(name)
    const review = (kind, title, detail) => tree && !tree.current
      ? add(kind, title, detail + ' · ' + tree.name, 'Open', tree.path)
      : add(kind, title, detail)
    if (tree?.linked && !tree.current && !tree.locked && name !== base && merged.has(name) && tip.oid !== trunk.oid) {
      items.push({ kind: 'mergedTree', title: name + ' is merged into ' + base, detail: tree.path,
        action: 'Remove', path: tree.path, head: tip.oid, branch: name, base })
    } else if (tip.gone) {
      review('gone', 'Missing upstream for ' + name, 'Check the tracking branch after fetching.')
    }
  }
  return items.sort((a, b) => priority[b.kind] - priority[a.kind])
}
