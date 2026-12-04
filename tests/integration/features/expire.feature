Feature: A silent run expires
  In order to close a run whose session never returns
  As an operator
  I want the recover task to fail it after the timeout

  The timeout is 2 seconds and the recover task runs every second.
  [RUN_ID] is the id just returned by analyze.
  [TIMESTAMP] is a present, non-empty instant.
  [SINCE:1h] is one hour before the until of the same input.

  Background:
    Given the file "[CURRENT_DIR]/prompts/reading.md" contains
      """
      Lis le mesh.
      """
    Given the service is running with the following configuration
      """
      kontiki:
        amqp:
          url: amqp://guest:guest@localhost/
        http:
          disable: true
        registration:
          disable: true
        peers:
          ai: kontiki-ai
      logging:
        version: 1
        disable_existing_loggers: false
        formatters:
          default:
            format: "%(asctime)s - %(name)s - %(levelname)s - %(message)s"
        handlers:
          file:
            class: logging.FileHandler
            formatter: default
            filename: "[CURRENT_DIR]/observer-expire.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: "[CURRENT_DIR]/observer.sqlite"
        cron: "0 0 1 1 *"
        prompt: "[CURRENT_DIR]/prompts/reading.md"
        run_timeout_seconds: 2
        recover_interval_seconds: 1
      """

  Scenario: A run with no terminal event expires
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "1h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "1h",
          "since": "[SINCE:1h]",
          "until": "[TIMESTAMP]",
          "brief": {"established": [], "hypotheses": []},
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "brief_edits", "trait"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
            "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
            "observations": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["kind", "service", "text"],
                "properties": {
                  "kind": {"type": "string", "minLength": 1},
                  "service": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "severity": {"type": ["string", "null"]},
                  "flow_id": {"type": ["string", "null"]},
                  "exception_id": {"type": ["string", "null"]},
                  "context_id": {"type": ["string", "null"]}
                }
              }
            },
            "brief_edits": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["op", "scope"],
                "properties": {
                  "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                  "scope": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["kind"],
                    "properties": {
                      "kind": {"enum": ["system", "group", "service"]},
                      "name": {"type": "string", "minLength": 1}
                    }
                  },
                  "id": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "question": {"type": "string", "minLength": 1},
                  "reason": {"type": "string", "minLength": 1}
                }
              }
            }
          }
        }
      }
      """
    When 5 seconds have passed
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "1h",
        "status": "failed",
        "trait": null,
        "synthesis": null,
        "observations": [],
        "brief_edits": [],
        "code": "EXPIRED",
        "message": "Run timed out."
      }
      """

  Scenario: A ready run stays ready after the timeout
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "1h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "1h",
          "since": "[SINCE:1h]",
          "until": "[TIMESTAMP]",
          "brief": {"established": [], "hypotheses": []},
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "brief_edits", "trait"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
            "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
            "observations": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["kind", "service", "text"],
                "properties": {
                  "kind": {"type": "string", "minLength": 1},
                  "service": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "severity": {"type": ["string", "null"]},
                  "flow_id": {"type": ["string", "null"]},
                  "exception_id": {"type": ["string", "null"]},
                  "context_id": {"type": ["string", "null"]}
                }
              }
            },
            "brief_edits": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["op", "scope"],
                "properties": {
                  "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                  "scope": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["kind"],
                    "properties": {
                      "kind": {"enum": ["system", "group", "service"]},
                      "name": {"type": "string", "minLength": 1}
                    }
                  },
                  "id": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "question": {"type": "string", "minLength": 1},
                  "reason": {"type": "string", "minLength": 1}
                }
              }
            }
          }
        }
      }
      """
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "Rien à signaler.",
          "observations": [],
          "brief_edits": [],
          "trait": "stable"
        }
      }
      """
    When 5 seconds have passed
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "1h",
        "status": "ready",
        "trait": "stable",
        "synthesis": "Rien à signaler.",
        "observations": [],
        "brief_edits": [],
        "code": null,
        "message": null
      }
      """
