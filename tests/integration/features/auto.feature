Feature: The auto reading follows the last ready run
  In order to read the mesh on a schedule without skipping a failed window
  As an operator
  I want each auto run to start where the previous ready auto ended

  One auto runs at a time. A manual run may run during it and does not move
  this cursor. The first auto has no since: the reading starts at retained_from.
  [RUN_ID:first], [RUN_ID:second] and [RUN_ID:third] are the refs of the
  ai.run.requested events in that order.
  [UNTIL:first] is the until of the first auto run. Later payloads that repeat
  it are that same instant. [UNTIL:second] and [UNTIL:third] are the same for
  their own runs.
  [TIMESTAMP] is a present, non-empty instant.
  [SINCE:24h] is twenty-four hours before the until of the same input.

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
            filename: "[CURRENT_DIR]/observer-auto.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: "[CURRENT_DIR]/observer.sqlite"
        cron: "0 0 1 1 *"
        prompt: "[CURRENT_DIR]/prompts/reading.md"
        run_timeout_seconds: 900
        recover_interval_seconds: 3600
      """

  Scenario: A failed auto does not advance the cursor
    When the reading cron runs
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID:first]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "auto",
          "scope": {"kind": "system"},
          "since": null,
          "until": "[UNTIL:first]",
          "briefs": []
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
        "ref": "[RUN_ID:first]",
        "result": {
          "synthesis": "Rien à signaler.",
          "observations": [],
          "brief_edits": [],
          "trait": "stable"
        }
      }
      """
    When the reading cron runs
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID:second]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "auto",
          "scope": {"kind": "system"},
          "since": "[UNTIL:first]",
          "until": "[UNTIL:second]",
          "briefs": []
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
    When kontiki-ai returns the ai.run.failed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID:second]",
        "code": "MAX_RUN_SECONDS",
        "message": "Run time limit exceeded: 180s"
      }
      """
    When the reading cron runs
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID:third]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "auto",
          "scope": {"kind": "system"},
          "since": "[UNTIL:first]",
          "until": "[UNTIL:third]",
          "briefs": []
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
    When I call the RPC list_reports on the service with the following arguments
      """
      {}
      """
    Then the RPC response is
      """
      [
        {
          "id": "[RUN_ID:third]",
          "at": "[TIMESTAMP]",
          "origin": "auto",
          "scope": {"kind": "system"},
          "window": null,
          "status": "pending",
          "trait": null
        },
        {
          "id": "[RUN_ID:second]",
          "at": "[TIMESTAMP]",
          "origin": "auto",
          "scope": {"kind": "system"},
          "window": null,
          "status": "failed",
          "trait": null
        },
        {
          "id": "[RUN_ID:first]",
          "at": "[TIMESTAMP]",
          "origin": "auto",
          "scope": {"kind": "system"},
          "window": null,
          "status": "ready",
          "trait": "stable"
        }
      ]
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID:second]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID:second]",
        "at": "[TIMESTAMP]",
        "origin": "auto",
        "scope": {"kind": "system"},
        "window": null,
        "status": "failed",
        "trait": null,
        "synthesis": null,
        "observations": [],
        "brief_edits": [],
        "code": "MAX_RUN_SECONDS",
        "message": "Run time limit exceeded: 180s"
      }
      """

  Scenario: A second auto does not start while one is pending
    When the reading cron runs
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID:first]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "auto",
          "scope": {"kind": "system"},
          "since": null,
          "until": "[UNTIL:first]",
          "briefs": []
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
    When the reading cron runs
    Then the service does not publish an ai.run.requested event
    When I call the RPC list_reports on the service with the following arguments
      """
      {}
      """
    Then the RPC response is
      """
      [
        {
          "id": "[RUN_ID:first]",
          "at": "[TIMESTAMP]",
          "origin": "auto",
          "scope": {"kind": "system"},
          "window": null,
          "status": "pending",
          "trait": null
        }
      ]
      """

  Scenario: A manual run does not move the auto cursor
    When the reading cron runs
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID:auto]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "auto",
          "scope": {"kind": "system"},
          "since": null,
          "until": "[UNTIL:auto]",
          "briefs": []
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
        "ref": "[RUN_ID:auto]",
        "result": {
          "synthesis": "Rien à signaler.",
          "observations": [],
          "brief_edits": [],
          "trait": "stable"
        }
      }
      """
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID:manual]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID:manual]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "[SINCE:24h]",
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
        "ref": "[RUN_ID:manual]",
        "result": {
          "synthesis": "Lecture du groupe.",
          "observations": [],
          "brief_edits": [
            {
              "op": "add",
              "scope": {"kind": "group", "name": "earth"},
              "text": "Le délai grossit le matin.",
              "question": "La lecture suivante le revoit-elle ?"
            }
          ],
          "trait": "mixed"
        }
      }
      """
    When the reading cron runs
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID:next]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "auto",
          "scope": {"kind": "system"},
          "since": "[UNTIL:auto]",
          "until": "[UNTIL:next]",
          "briefs": []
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
    When I call the RPC get_brief on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"}
      }
      """
    Then the RPC response is
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "established": [],
        "hypotheses": []
      }
      """
