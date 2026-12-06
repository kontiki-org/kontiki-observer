Feature: Only an auto run rewrites the notes
  In order to keep what a later reading has reviewed
  As an operator
  I want adds to stay hypotheses until a following auto confirms them

  The service assigns an id when it applies an add. confirm, revise, reopen
  and retire name that id. An id that was not on the notes before the run is
  refused, and then none of that run's edits are applied.
  Hypotheses are returned in the order they were added.
  [ENTRY_ID:delay] and [ENTRY_ID:quiet] are the ids assigned to those adds.
  [RUN_ID:first], [RUN_ID:second] and [RUN_ID:third] are the refs of the auto
  runs, in order. A completion that names one of them uses the auto run just
  started when that ref was not asserted on a publish.
  [RUN_ID:manual] is the id returned by analyze.
  [UNTIL:first] is the until of the first auto run.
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
            filename: "[CURRENT_DIR]/observer-notes.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: "[CURRENT_DIR]/observer.sqlite"
        cron: "0 0 1 1 *"
        ai:
          prompt: "[CURRENT_DIR]/prompts/reading.md"
          profile: ops
        run_timeout_seconds: 900
        recover_interval_seconds: 3600
        logs:
          directory: "[CURRENT_DIR]/service-logs"
          max_lines: 4
      """

  Scenario: The next auto confirms one hypothesis and leaves the other
    When I call the RPC get_notes on the service with the following arguments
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
          "notes": []
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "note_edits"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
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
            "note_edits": {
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
          "synthesis": "Deux hypothèses sur earth.",
          "observations": [],
          "note_edits": [
            {
              "op": "add",
              "scope": {"kind": "group", "name": "earth"},
              "text": "Le délai grossit le matin.",
              "question": "La lecture suivante le revoit-elle ?"
            },
            {
              "op": "add",
              "scope": {"kind": "group", "name": "earth"},
              "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
              "question": "La lecture suivante retrouve-t-elle ce creux ?"
            }
          ]
        }
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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
        "hypotheses": [
          {
            "id": "[ENTRY_ID:delay]",
            "text": "Le délai grossit le matin.",
            "question": "La lecture suivante le revoit-elle ?"
          },
          {
            "id": "[ENTRY_ID:quiet]",
            "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
            "question": "La lecture suivante retrouve-t-elle ce creux ?"
          }
        ]
      }
      """
    When I call the RPC get_notes on the service with the following arguments
      """
      {
        "scope": {"kind": "system"}
      }
      """
    Then the RPC response is
      """
      {
        "scope": {"kind": "system"},
        "established": [],
        "hypotheses": []
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID:first]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID:first]",
        "at": "[TIMESTAMP]",
        "origin": "auto",
        "scope": {"kind": "system"},
        "window": null,
        "status": "ready",
        "synthesis": "Deux hypothèses sur earth.",
        "observations": [],
        "note_edits": [
          {
            "op": "add",
            "scope": {"kind": "group", "name": "earth"},
            "id": "[ENTRY_ID:delay]",
            "text": "Le délai grossit le matin.",
            "question": "La lecture suivante le revoit-elle ?"
          },
          {
            "op": "add",
            "scope": {"kind": "group", "name": "earth"},
            "id": "[ENTRY_ID:quiet]",
            "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
            "question": "La lecture suivante retrouve-t-elle ce creux ?"
          }
        ],
        "code": null,
        "message": null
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
          "until": "[TIMESTAMP]",
          "notes": [
            {
              "scope": {"kind": "group", "name": "earth"},
              "established": [],
              "hypotheses": [
                {
                  "id": "[ENTRY_ID:delay]",
                  "text": "Le délai grossit le matin.",
                  "question": "La lecture suivante le revoit-elle ?"
                },
                {
                  "id": "[ENTRY_ID:quiet]",
                  "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
                  "question": "La lecture suivante retrouve-t-elle ce creux ?"
                }
              ]
            }
          ]
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "note_edits"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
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
            "note_edits": {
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
        "ref": "[RUN_ID:second]",
        "result": {
          "synthesis": "Le délai est confirmé. Le creux reste une hypothèse.",
          "observations": [],
          "note_edits": [
            {
              "op": "confirm",
              "scope": {"kind": "group", "name": "earth"},
              "id": "[ENTRY_ID:delay]"
            }
          ]
        }
      }
      """
    When I call the RPC get_notes on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"}
      }
      """
    Then the RPC response is
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "established": [
          {
            "id": "[ENTRY_ID:delay]",
            "text": "Le délai grossit le matin."
          }
        ],
        "hypotheses": [
          {
            "id": "[ENTRY_ID:quiet]",
            "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
            "question": "La lecture suivante retrouve-t-elle ce creux ?"
          }
        ]
      }
      """

  Scenario: A confirm of an unknown id applies nothing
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
          "notes": []
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "note_edits"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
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
            "note_edits": {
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
          "synthesis": "Confirmation sans entrée.",
          "observations": [],
          "note_edits": [
            {
              "op": "add",
              "scope": {"kind": "group", "name": "earth"},
              "text": "Le délai grossit le matin.",
              "question": "La lecture suivante le revoit-elle ?"
            },
            {
              "op": "confirm",
              "scope": {"kind": "group", "name": "earth"},
              "id": "missing"
            }
          ]
        }
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID:first]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID:first]",
        "at": "[TIMESTAMP]",
        "origin": "auto",
        "scope": {"kind": "system"},
        "window": null,
        "status": "failed",
        "synthesis": null,
        "observations": [],
        "note_edits": [],
        "code": "UNUSABLE_RESULT",
        "message": "Note edit targets an unknown entry."
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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

  Scenario: Revise changes the text and leaves the entry a hypothesis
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
          "notes": []
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "note_edits"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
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
            "note_edits": {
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
          "synthesis": "Une hypothèse.",
          "observations": [],
          "note_edits": [
            {
              "op": "add",
              "scope": {"kind": "group", "name": "earth"},
              "text": "Le délai grossit le matin.",
              "question": "La lecture suivante le revoit-elle ?"
            }
          ]
        }
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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
        "hypotheses": [
          {
            "id": "[ENTRY_ID:delay]",
            "text": "Le délai grossit le matin.",
            "question": "La lecture suivante le revoit-elle ?"
          }
        ]
      }
      """
    When the reading cron runs
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID:second]",
        "result": {
          "synthesis": "Le texte change.",
          "observations": [],
          "note_edits": [
            {
              "op": "revise",
              "scope": {"kind": "group", "name": "earth"},
              "id": "[ENTRY_ID:delay]",
              "text": "Le délai du matin s'est stabilisé.",
              "question": "La lecture suivante le revoit-elle ?"
            }
          ]
        }
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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
        "hypotheses": [
          {
            "id": "[ENTRY_ID:delay]",
            "text": "Le délai du matin s'est stabilisé.",
            "question": "La lecture suivante le revoit-elle ?"
          }
        ]
      }
      """

  Scenario: Reopen moves an established entry back to the hypotheses
    When the reading cron runs
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID:first]",
        "result": {
          "synthesis": "Une hypothèse.",
          "observations": [],
          "note_edits": [
            {
              "op": "add",
              "scope": {"kind": "group", "name": "earth"},
              "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
              "question": "La lecture suivante retrouve-t-elle ce creux ?"
            }
          ]
        }
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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
        "hypotheses": [
          {
            "id": "[ENTRY_ID:quiet]",
            "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
            "question": "La lecture suivante retrouve-t-elle ce creux ?"
          }
        ]
      }
      """
    When the reading cron runs
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID:second]",
        "result": {
          "synthesis": "Le creux est confirmé.",
          "observations": [],
          "note_edits": [
            {
              "op": "confirm",
              "scope": {"kind": "group", "name": "earth"},
              "id": "[ENTRY_ID:quiet]"
            }
          ]
        }
      }
      """
    When the reading cron runs
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID:third]",
        "result": {
          "synthesis": "Le creux redevient une question.",
          "observations": [],
          "note_edits": [
            {
              "op": "reopen",
              "scope": {"kind": "group", "name": "earth"},
              "id": "[ENTRY_ID:quiet]",
              "question": "Est-ce encore le rythme normal ?"
            }
          ]
        }
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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
        "hypotheses": [
          {
            "id": "[ENTRY_ID:quiet]",
            "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
            "question": "Est-ce encore le rythme normal ?"
          }
        ]
      }
      """

  Scenario: Retire drops the entry and keeps the reason on the report
    When the reading cron runs
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID:first]",
        "result": {
          "synthesis": "Une hypothèse.",
          "observations": [],
          "note_edits": [
            {
              "op": "add",
              "scope": {"kind": "group", "name": "earth"},
              "text": "Le délai grossit le matin.",
              "question": "La lecture suivante le revoit-elle ?"
            }
          ]
        }
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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
        "hypotheses": [
          {
            "id": "[ENTRY_ID:delay]",
            "text": "Le délai grossit le matin.",
            "question": "La lecture suivante le revoit-elle ?"
          }
        ]
      }
      """
    When the reading cron runs
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID:second]",
        "result": {
          "synthesis": "Le délai est revenu au rythme des notes.",
          "observations": [],
          "note_edits": [
            {
              "op": "retire",
              "scope": {"kind": "group", "name": "earth"},
              "id": "[ENTRY_ID:delay]",
              "reason": "Le délai est revenu au rythme des notes."
            }
          ]
        }
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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
        "status": "ready",
        "synthesis": "Le délai est revenu au rythme des notes.",
        "observations": [],
        "note_edits": [
          {
            "op": "retire",
            "scope": {"kind": "group", "name": "earth"},
            "id": "[ENTRY_ID:delay]",
            "reason": "Le délai est revenu au rythme des notes."
          }
        ],
        "code": null,
        "message": null
      }
      """

  Scenario: A manual run does not apply its edits
    When the reading cron runs
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID:first]",
        "result": {
          "synthesis": "Une hypothèse.",
          "observations": [],
          "note_edits": [
            {
              "op": "add",
              "scope": {"kind": "group", "name": "earth"},
              "text": "Le délai grossit le matin.",
              "question": "La lecture suivante le revoit-elle ?"
            }
          ]
        }
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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
        "hypotheses": [
          {
            "id": "[ENTRY_ID:delay]",
            "text": "Le délai grossit le matin.",
            "question": "La lecture suivante le revoit-elle ?"
          }
        ]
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
          "notes": {
            "established": [],
            "hypotheses": [
              {
                "id": "[ENTRY_ID:delay]",
                "text": "Le délai grossit le matin.",
                "question": "La lecture suivante le revoit-elle ?"
              }
            ]
          },
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "note_edits"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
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
            "note_edits": {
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
          "note_edits": [
            {
              "op": "confirm",
              "scope": {"kind": "group", "name": "earth"},
              "id": "[ENTRY_ID:delay]"
            }
          ]
        }
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID:manual]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID:manual]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "status": "ready",
        "synthesis": "Lecture du groupe.",
        "observations": [],
        "note_edits": [],
        "code": null,
        "message": null
      }
      """
    When I call the RPC get_notes on the service with the following arguments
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
        "hypotheses": [
          {
            "id": "[ENTRY_ID:delay]",
            "text": "Le délai grossit le matin.",
            "question": "La lecture suivante le revoit-elle ?"
          }
        ]
      }
      """
