// GitHub runs this at the action's step, and once more when the job ends, whether it failed or not. Only an action in JavaScript
// gets the second
const { appendFileSync } = require('node:fs')
const { spawnSync } = require('node:child_process')

const ends = process.env.STATE_started === 'yes'
if (!ends) appendFileSync(process.env.GITHUB_STATE, 'started=yes\n')
const { status, error } = spawnSync('bash', [`${__dirname}/${ends ? 'stop' : 'start'}.sh`], { stdio: 'inherit' })
if (error) console.error(error.message)
process.exitCode = status ?? 1
