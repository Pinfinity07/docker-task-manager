const express = require("express");
const helmet = require("helmet");
const pool = require("./db");
const loadConfig = require("./config");

const {
  createTaskSchema,
  updateTaskSchema,
  taskIdSchema,
} = require("./validation/taskSchemas");

const validate = require("./validation/validate");

const app = express();
const PORT = process.env.PORT || 5003;

app.use(helmet());
app.use(express.json());

app.get("/api/health", (req, res) => {
  res.json({ status: "ok" });
});

app.get("/api/tasks", async (req, res) => {
  try {
    const [rows] = await pool.query("SELECT * FROM tasks");

    res.json(rows);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to fetch tasks" });
  }
});

app.post("/api/tasks", async (req, res) => {
  try {
    const validation = validate(createTaskSchema, req.body ?? {});

    if (!validation.success) {
      return res.status(400).json({
        error: validation.error,
      });
    }

    const { title, description } = validation.data;

    const [result] = await pool.query(
      "INSERT INTO tasks (title, description) VALUES (?, ?)",
      [title, description || null],
    );

    const [rows] = await pool.query("SELECT * FROM tasks WHERE id = ?", [
      result.insertId,
    ]);

    res.status(201).json(rows[0]);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to create task" });
  }
});

app.patch("/api/tasks/:id", async (req, res) => {
  try {
    const idValidation = validate(taskIdSchema, req.params.id);

    if (!idValidation.success) {
      return res.status(400).json({
        error: "Invalid task ID",
      });
    }

    const validation = validate(updateTaskSchema, req.body ?? {});

    if (!validation.success) {
      return res.status(400).json({
        error: validation.error,
      });
    }

    const id = idValidation.data;

    // Only the fields that were sent are updated. Keys come from the Zod
    // schema (unknown keys are stripped), and mysql2 escapes the SET object.
    const changes = { ...validation.data };

    if ("description" in changes) {
      changes.description = changes.description || null;
    }

    const [result] = await pool.query("UPDATE tasks SET ? WHERE id = ?", [
      changes,
      id,
    ]);

    if (result.affectedRows === 0) {
      return res.status(404).json({ error: "Task not found" });
    }

    const [rows] = await pool.query("SELECT * FROM tasks WHERE id = ?", [id]);

    res.json(rows[0]);
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to update task" });
  }
});

app.delete("/api/tasks/:id", async (req, res) => {
  try {
    const idValidation = validate(taskIdSchema, req.params.id);

    if (!idValidation.success) {
      return res.status(400).json({
        error: "Invalid task ID",
      });
    }

    const id = idValidation.data;

    const [result] = await pool.query(
      "DELETE FROM tasks WHERE id = ?",
      [id],
    );

    if (result.affectedRows === 0) {
      return res.status(404).json({ error: "Task not found" });
    }

    res.status(204).send();
  } catch (error) {
    console.error(error);
    res.status(500).json({ error: "Failed to delete task" });
  }
});

// Checking if the script is being run directly or being imported as a module.
// If it's run directly, start the server.
if (require.main === module) {
  // Stop with a readable message if a required setting is missing.
  try {
    loadConfig();
  } catch (error) {
    console.error(error.message);
    process.exit(1);
  }

  app.listen(PORT, () => {
    console.log(`Server running on http://localhost:${PORT}`);
  });
}

// Exporting the app instance for testing purposes.
module.exports = app;