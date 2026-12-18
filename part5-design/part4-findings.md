1. SQL injection: CONFIRMED (HTTP 200, response: [{'author': 'quotes', 'id': 1, 'text': 'CREATE TABLE quotes (id INTEGER PRIMARY KEY, author TEXT, text TEXT)'}])
2. Code execution from request body: CONFIRMED (HTTP 500, marker file created: True)
