import datetime as dt
import unittest
from issue_maintenance import decision, MARK, WAIT

NOW = dt.datetime(2026, 12, 13, tzinfo=dt.timezone.utc)
OLD = '2026-11-28T00:00:00Z'
RECENT = '2026-12-12T00:00:00Z'

class MaintenanceTest(unittest.TestCase):
    def setUp(self):
        self.issue = {'state':'open', 'labels':[{'name':WAIT}], 'updated_at':OLD}
        self.events = [{'event':'labeled','label':{'name':WAIT},'created_at':OLD}]
        self.comments = [{'author_association':'OWNER','created_at':OLD,'body':MARK,'user':{'type':'User'}}]

    def check(self, expected):
        self.assertEqual(decision(self.issue,self.events,self.comments,NOW),expected)

    def test_expired(self): self.check('close')
    def test_recent_activity(self):
        self.issue['updated_at']=RECENT; self.check('skip')
    def test_missing_request(self):
        self.comments=[]; self.check('skip')
    def test_untrusted_request(self):
        self.comments[0]['author_association']='NONE'; self.check('skip')
    def test_confirmed(self):
        self.issue['labels'].append({'name':'confirmed'}); self.check('skip')
    def test_hardware(self):
        self.issue['labels'].append({'name':'needs-hardware'}); self.check('skip')
    def test_release(self):
        self.issue['labels'].append({'name':'awaiting-release'}); self.check('skip')
    def test_reporter_response(self):
        self.comments.append({'author_association':'NONE','created_at':RECENT,'body':'new evidence','user':{'type':'User'}}); self.check('reply')
    def test_reporter_is_collaborator(self):
        self.issue['user']={'login':'reporter'}
        self.comments.append({'author_association':'COLLABORATOR','created_at':RECENT,'body':'evidence','user':{'type':'User','login':'reporter'}}); self.check('reply')
    def test_same_second_response(self):
        self.comments[0]['id']=1
        self.comments.append({'id':2,'author_association':'NONE','created_at':OLD,'body':'evidence','user':{'type':'User'}}); self.check('reply')
    def test_bot_response(self):
        self.comments.append({'author_association':'NONE','created_at':RECENT,'body':'bot','user':{'type':'Bot'}}); self.check('close')
    def test_relabel_requires_new_request(self):
        self.events.append({'event':'labeled','label':{'name':WAIT},'created_at':RECENT}); self.check('skip')
    def test_unlabelled(self):
        self.issue['labels']=[]; self.check('skip')
    def test_pr(self):
        self.issue['pull_request']={}; self.check('skip')

if __name__ == '__main__': unittest.main()
