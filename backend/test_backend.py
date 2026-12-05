import requests

url = "http://localhost:8000/identify-object"
files = {'file': ('dummy.jpg', open('dummy.jpg', 'rb'), 'image/jpeg')}
data = {'model_size': 'n'}

try:
    response = requests.post(url, files=files, data=data)
    print("Status Code:", response.status_code)
    print("Response Text:", response.text)
except Exception as e:
    print("Error:", e)
