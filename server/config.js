const { z } = require("zod");

// The settings the API needs to run. Checked once at startup so a missing or
// mistyped variable stops the container with a clear message, instead of
// failing later on the first database query.
const required = (name) =>
  z
    .string({ error: `${name} is required` })
    .trim()
    .min(1, `${name} is required`);

const port = (name, fallback) =>
  z.coerce
    .number({ error: `${name} must be a number` })
    .int(`${name} must be a whole number`)
    .min(1, `${name} must be between 1 and 65535`)
    .max(65535, `${name} must be between 1 and 65535`)
    .default(fallback);

const envSchema = z.object({
  PORT: port("PORT", 5003),
  DB_HOST: required("DB_HOST"),
  DB_USER: required("DB_USER"),
  DB_PASSWORD: required("DB_PASSWORD"),
  DB_NAME: required("DB_NAME"),
  DB_PORT: port("DB_PORT", 3306),
});

function loadConfig(env = process.env) {
  // Treat empty strings like unset values, so `DB_PORT=` falls back to the
  // default and `DB_PASSWORD=` is reported as missing.
  const values = Object.fromEntries(
    Object.keys(envSchema.shape).map((key) => [
      key,
      env[key] === "" ? undefined : env[key],
    ]),
  );

  const result = envSchema.safeParse(values);

  if (!result.success) {
    const problems = result.error.issues.map((issue) => `- ${issue.message}`);

    throw new Error(`Invalid configuration:\n${problems.join("\n")}`);
  }

  const config = result.data;

  return {
    port: config.PORT,
    db: {
      host: config.DB_HOST,
      user: config.DB_USER,
      password: config.DB_PASSWORD,
      database: config.DB_NAME,
      port: config.DB_PORT,
    },
  };
}

module.exports = loadConfig;
