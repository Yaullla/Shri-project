import unittest
from cloud_worker import run_once

class CloudWorkerTests(unittest.TestCase):
    def setUp(self):
        self.job={"id":"00000000-0000-0000-0000-000000000001","chat_id":"-100123","body":"Synthetic post","photo_file_id":None}
        self.calls=[];self.finishes=[]
    def rpc(self,n,p):
        if n=="sam_marketing_claim":return self.job
        self.finishes.append(p)
    def telegram(self,t,m,p):
        self.calls.append(m)
        if m=="sendMessage":
            self.assertFalse(p["allow_paid_broadcast"])
        return {"getMe":{"id":1,"is_bot":True,"username":"SamobrankaLankaBot"},"getChat":{"id":-100123,"type":"supergroup","permissions":{"can_send_messages":True}},"getChatMember":{"status":"member"},"sendMessage":{"message_id":5}}[m]
    def test_idle(self):
        self.job=None;self.assertEqual(run_once(self.rpc,self.telegram,"x")["status"],"idle");self.assertEqual(self.calls,[])
    def test_send(self):
        self.assertEqual(run_once(self.rpc,self.telegram,"x")["status"],"sent")
        self.assertEqual(self.calls.count("sendMessage"),1);self.assertTrue(self.finishes[0]["p_sent"])
    def test_private_blocked(self):
        self.job["chat_id"]="123"
        self.assertEqual(run_once(self.rpc,self.telegram,"x")["status"],"needs_review");self.assertEqual(self.calls,[])
    def test_send_failure_no_retry(self):
        def fail(t,m,p):
            if m=="sendMessage":
                self.calls.append(m);raise RuntimeError()
            return self.telegram(t,m,p)
        self.assertEqual(run_once(self.rpc,fail,"x")["status"],"needs_review")
        self.assertEqual(self.calls.count("sendMessage"),1);self.assertFalse(self.finishes[0]["p_sent"])
if __name__=="__main__":unittest.main()
