const loadConfig = require("../config");

const validEnv = {
  DB_HOST: "mysql",
  DB_USER: "task_manager",
  DB_PASSWORD: "secret",
  DB_NAME: "task_manager",
};

describe("loadConfig", () => {
  test("should read database settings and apply port defaults", () => {
    expect(loadConfig(validEnv)).toEqual({
      port: 5003,
      db: {
        host: "mysql",
        user: "task_manager",
        password: "secret",
        database: "task_manager",
        port: 3306,
      },
    });
  });

  test("should convert ports to numbers", () => {
    const config = loadConfig({ ...validEnv, PORT: "8080", DB_PORT: "3307" });

    expect(config.port).toBe(8080);
    expect(config.db.port).toBe(3307);
  });

  test("should treat empty ports as unset", () => {
    const config = loadConfig({ ...validEnv, PORT: "", DB_PORT: "" });

    expect(config.port).toBe(5003);
    expect(config.db.port).toBe(3306);
  });

  test("should list every missing setting", () => {
    expect(() => loadConfig({})).toThrow(
      [
        "Invalid configuration:",
        "- DB_HOST is required",
        "- DB_USER is required",
        "- DB_PASSWORD is required",
        "- DB_NAME is required",
      ].join("\n"),
    );
  });

  test("should reject empty and blank values", () => {
    expect(() => loadConfig({ ...validEnv, DB_PASSWORD: "" })).toThrow(
      "DB_PASSWORD is required",
    );
    expect(() => loadConfig({ ...validEnv, DB_HOST: "   " })).toThrow(
      "DB_HOST is required",
    );
  });

  test("should reject invalid ports", () => {
    expect(() => loadConfig({ ...validEnv, DB_PORT: "abc" })).toThrow(
      "DB_PORT must be a number",
    );
    expect(() => loadConfig({ ...validEnv, PORT: "70000" })).toThrow(
      "PORT must be between 1 and 65535",
    );
    expect(() => loadConfig({ ...validEnv, PORT: "80.5" })).toThrow(
      "PORT must be a whole number",
    );
  });
});
