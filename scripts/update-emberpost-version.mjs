import { readFile, writeFile } from 'node:fs/promises'

const [version, pythonVersion] = process.argv.slice(2)
const exactVersion = /^\d+\.\d+\.\d+$/

if (!version || !exactVersion.test(version)) {
  throw new Error(
    'usage: node scripts/update-emberpost-version.mjs <x.y.z> [python-major.minor]'
  )
}

if (pythonVersion && !/^\d+\.\d+$/.test(pythonVersion)) {
  throw new Error('Expected a Python major.minor version')
}

const compatibilityPath = '.github/emberpost-compatibility.json'
const compatibility = JSON.parse(await readFile(compatibilityPath, 'utf8'))
const previousVersion = compatibility.emberpost_version

if (!exactVersion.test(previousVersion || '')) {
  throw new Error(
    `${compatibilityPath} does not contain a stable Emberpost version`
  )
}

compatibility.emberpost_version = version
if (pythonVersion) compatibility.python_version = pythonVersion
await writeFile(
  compatibilityPath,
  `${JSON.stringify(compatibility, null, 2)}\n`,
  'utf8'
)

const readmePath = 'README.md'
const readme = await readFile(readmePath, 'utf8')
const pin = /^(\s*emberpost-version: ')(\d+\.\d+\.\d+)'/gm
if (![...readme.matchAll(pin)].some((match) => match[2] === previousVersion)) {
  throw new Error(`${readmePath} does not contain Emberpost ${previousVersion}`)
}
let updated = readme.replace(pin, (line, prefix, current) =>
  current === previousVersion ? prefix + version + "'" : line
)
if (pythonVersion) {
  const example = /^([ \t]*python-version: ')\d+\.\d+'/gm
  if (![...updated.matchAll(example)].length) {
    throw new Error('Missing Python version example in README.md')
  }
  updated = updated.replace(
    example,
    (_, prefix) => prefix + pythonVersion + "'"
  )
}
await writeFile(readmePath, updated)

console.log(
  `Updated the tested Emberpost version from ${previousVersion} to ${version}`
)
