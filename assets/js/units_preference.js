// Which units a reader gets before choosing: their stored choice, else US
// customary units for US English and metric units for everyone else. Pure.
export const UNIT_SYSTEMS = ["us", "metric"];
export const STORAGE_KEY = "typhoon-saturday:units";

export function preferredUnits(stored, language) {
  if (UNIT_SYSTEMS.includes(stored)) return stored;
  return String(language ?? "").toLowerCase() === "en-us" ? "us" : "metric";
}
