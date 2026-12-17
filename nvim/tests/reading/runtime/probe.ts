function inspect(name: string) {
  const value = name.toUpperCase()
  return value.toLowerCase()
}
const result = inspect("ok")
const sizes = [1, 2].map(x => Math.abs(x))
class Local {
  toUpperCase() { return inspect("ok") }
}
const copy = new Local().toUpperCase()
