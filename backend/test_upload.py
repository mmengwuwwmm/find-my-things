import requests

url = "http://localhost:8000/identify-object"
files = {'file': open('latest_upload.jpg', 'rb')}
data = {'model_size': 'n'}

response = requests.post(url, files=files, data=data)
print(response.status_code)
print(response.text)
