// Recommendations use local refs only. A merged tip says nothing about edits in another worktree.
// edited(path) says whether another worktree has uncommitted changes.
export function reminders(repo, run, branch, tips, base, prunable, edited) {
  const { working, operation, tracking, destination, trees } = repo
  const items = []
  // Protect work and unblock Git first. Within each tier, prefer issues outside
  // the current view over things already visible in History or Changes.
  const priority = {
    conflicts: 100, operation: 95, detached: 90,
    diverged: 80, mergedTree: 75, detachedTree: 72, missingTree: 70, gone: 65, push: 60, pull: 59, unpushed: 58, publish: 55, unmerged: 50
  }
  const add = (kind, title, detail, action = '', path = '') => items.push({ kind, title, detail, action, path })
  const current = tips.get(branch)
  const count = (n, noun = 'commit') => n + ' ' + noun + (n === 1 ? '' : 's')
  // Looking at an old commit risks nothing. Only commits that no ref reaches can be lost.
  const loose = head => {
    try { return Number(run('rev-list', '--count', head, '--not', '--branches', '--remotes', '--tags', '--')) } catch { return 0 }
  }
  const conflicts = working.filter(([, code]) => code.includes('U') || ['AA', 'DD'].includes(code))
  if (conflicts.length) {
    add('conflicts', 'Review conflicts', conflicts.length + ' unresolved Git entries', 'Changes')
  } else if (operation) {
    const name = operation === 'pick' ? 'cherry-pick or revert' : operation
    add('operation', 'Finish the ' + name, 'Review your changes before continuing or aborting.', 'Changes')
  }
  if (!operation && branch === 'HEAD (no branch)') {
    const commits = loose(repo.head)
    if (commits) add('detached', count(commits) + ' on no branch', 'HEAD is detached. Create a branch to keep them before switching away.', 'History')
  }
  if (!operation && !conflicts.length && destination && tracking) {
    const { ahead, behind } = tracking
    const target = destination.remote + '/' + destination.ref.slice('refs/heads/'.length)
    if (ahead && behind) add('diverged', branch + ' has diverged', ahead + ' ahead and ' + behind + ' behind ' + target, 'Sync…')
    else if (ahead) add('push', 'Push ' + count(ahead), branch + ' → ' + target, 'Push')
    else if (behind) add('pull', 'Pull ' + count(behind), target + ' → ' + branch, 'Pull')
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
  if (current && !current.upstream && repo.hasRemote && branch === base && !operation)
    add('publish', 'No upstream for ' + branch, 'Publish this branch or set its upstream if you want to sync it.')
  if (prunable) add('missingTree', 'Review missing worktrees', 'Preview stale registrations with git worktree prune --dry-run.')
  // A squash merge lands a branch as one new commit. Look for one that left every file as the branch has it.
  const squashed = tip => {
    const changes = (...args) => run(...args, '--raw', '-z', '--no-abbrev', '--no-renames', '--')
    const pairs = text => [...text.matchAll(/:\d+ (\d+) \w+ (\w+) \w\0([^\0]*)/g)].map(([, mode, oid, path]) => [mode, oid, path].join(' '))
    try {
      const wanted = pairs(changes('diff', '--no-ext-diff', trunk.oid + '...' + tip.oid))
      return wanted.length > 0 && changes('log', '-500', '--ignore-missing', '--format=%x01', trunk.oid, 'refs/remotes/origin/' + base, '^' + tip.oid)
        .split('\x01').some(commit => { const found = new Set(pairs(commit)); return wanted.every(pair => found.has(pair)) })
    } catch { return false }
  }
  const unmerged = tip => {
    try {
      // Skip commits already copied to the base, or merged on the remote but not yet pulled.
      const missing = Number(run('rev-list', '--count', '--cherry-pick', '--right-only', '--no-merges', '--ignore-missing',
        trunk.oid + '...' + tip.oid, '^refs/remotes/origin/' + base, '--'))
      return missing && !squashed(tip) ? missing : 0
    } catch { return 0 }
  }
  // A worktree whose branch never got a commit is new, not finished, even after the base advances.
  const worked = name => {
    try { return /^(commit|cherry-pick|revert|am)\b/m.test(run('reflog', 'show', '--format=%gs', 'refs/heads/' + name, '--')) }
    catch { return false }
  }
  // The branch's own copy on a remote, if the remote's base already has all of it.
  // A new branch often tracks the base itself, so the names must match.
  const copy = (name, tip) => {
    if (tip.gone || !tip.upstream.startsWith('refs/remotes/') || tip.ref !== 'refs/heads/' + name) return null
    const landed = trunk.remote === tip.remote && trunk.upstream ? trunk.upstream : 'refs/remotes/' + tip.remote + '/' + base
    if (landed === tip.upstream) return null
    try {
      run('merge-base', '--is-ancestor', tip.upstream, landed)
      return { name: tip.remote, ref: tip.ref, oid: run('rev-parse', '--verify', tip.upstream) }
    } catch { return null }
  }
  // Git detaches a worktree during a rebase, but its branch is still in use.
  const holders = new Map(trees.map(tree => [tree.branch || tree.rebasing, tree]))
  for (const tree of trees) {
    if (!tree.detached || tree.current || tree.rebasing) continue
    const commits = loose(tree.head)
    if (commits) add('detachedTree', count(commits) + ' on no branch in ' + tree.name, 'Create a branch there to keep them.', 'Open', tree.path)
  }
  for (const [name, tip] of tips) {
    const tree = holders.get(name)
    const review = (kind, title, detail) => tree && !tree.current
      ? add(kind, title, detail + ' · ' + tree.name, 'Open', tree.path)
      : add(kind, title, detail)
    if (tree?.linked && !tree.current && !tree.locked && !tree.detached && name !== base && merged.has(name) && tip.oid !== trunk.oid &&
        worked(name) && !edited(tree.path)) {
      items.push({ kind: 'mergedTree', title: name + ' is merged into ' + base, detail: tree.path,
        action: 'Remove', path: tree.path, head: tip.oid, branch: name, base, remote: copy(name, tip) })
    } else if (tip.gone) {
      if (name !== base && merged.has(name)) review('gone', name + ' is merged and its upstream is gone',
        tree ? 'A worktree still has this branch checked out.' : 'The local branch is safe to delete.')
      else review('gone', 'Missing upstream for ' + name, 'The remote branch was deleted. Check for unmerged commits before deleting this one.')
    } else if (name === base && name !== branch && tip.upstream.startsWith('refs/remotes/') && repo.comparisons[name]?.ahead) {
      const { ahead, behind } = repo.comparisons[name]
      const target = tip.upstream.slice('refs/remotes/'.length)
      if (behind) review('unpushed', name + ' has diverged', ahead + ' ahead and ' + behind + ' behind ' + target)
      else review('unpushed', name + ' has ' + count(ahead, 'unpushed commit'), name + ' → ' + target)
    }
  }
  // Recent work that no worktree holds is easy to forget. Older branches are usually kept on purpose.
  const recent = Date.now() / 1000 - 7 * 24 * 60 * 60
  const idle = !trunk ? [] : [...tips].filter(([name, tip]) =>
    name !== base && !holders.has(name) && !tip.gone && !merged.has(name) && tip.date >= recent)
  // Name a stack of branches, or copies of one, once. Leave out work that an open branch builds on.
  const open = new Set([...tips].filter(([name]) => holders.has(name)).map(([, tip]) => tip.oid))
  let tops = new Set(idle.map(([, tip]) => tip.oid))
  if (new Set([...tops, ...open]).size > 1) {
    try { tops = new Set(run('merge-base', '--independent', ...tops, ...open).split('\n')) } catch { /* Show them all. */ }
  }
  for (const oid of tops) {
    const names = idle.filter(([, tip]) => tip.oid === oid).map(([name]) => name).sort((a, b) => a.length - b.length)
    if (!names.length || open.has(oid)) continue
    const missing = unmerged(tips.get(names[0]))
    if (missing) add('unmerged', names[0] + ' has ' + count(missing) + ' not in ' + base, 'Merge the branch if the work is finished.')
  }
  return items.sort((a, b) => priority[b.kind] - priority[a.kind])
}
